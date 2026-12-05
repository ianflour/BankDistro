-- BankDistro: bag and bank space per character, and where your spare bags should be equipped
local ADDON, ns = ...

local BAG_SLOTS = 4        -- normal bag slots (Bag_1..Bag_4)
local REAGENT_SLOT = 5     -- reagent bag slot, takes reagent bags only

---------------------------------------------------------------------------
-- Bag sizes
---------------------------------------------------------------------------
local sizePattern
local function SizeFromTooltip(id)
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
  if not sizePattern then
    local fmt = CONTAINER_SLOTS or "%d Slot %s"
    sizePattern = "^" .. fmt:gsub("%%d", "(%%d+)"):gsub("%%s", ".+")
  end
  local data = C_TooltipInfo.GetItemByID(id)
  for _, line in ipairs(data and data.lines or {}) do
    local text = line.leftText
    if type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
      local n = text:match(sizePattern) or text:match("^(%d+) Slot")
      if n then return tonumber(n) end
    end
  end
end

-- Number of slots a bag item has (remembered once seen equipped or read from its tooltip)
function ns.BagSize(id)
  local info = ns.db.items[id]
  if info and info.slots then return info.slots end
  local n = SizeFromTooltip(id)
  if n then
    ns.db.items[id] = ns.db.items[id] or {}
    ns.db.items[id].slots = n
  end
  return n
end

local function RememberSize(id, n)
  if id and n and n > 0 then
    ns.db.items[id] = ns.db.items[id] or {}
    ns.db.items[id].slots = n
  end
end

-- "bag" (general bag), "reagent", "special" (herb bag, soul bag, quiver...) or nil
function ns.BagKind(id)
  local _, _, _, equipLoc, _, classID, subID = C_Item.GetItemInfoInstant(id)
  if classID == 11 then return "special" end            -- quivers / ammo pouches
  if classID ~= 1 then return nil end
  if subID == 0 then return "bag" end
  if equipLoc == "INVTYPE_BAG" and subID == 11 then return "reagent" end
  return "special"
end

---------------------------------------------------------------------------
-- Scanning
---------------------------------------------------------------------------
-- c.bagSlots = { [1..5] = { id = itemID or nil, size = slots } }
function ns.ScanEquippedBags()
  if ns.demo then return end
  local me = ns.me
  if not me then return end
  local B = Enum and Enum.BagIndex or {}
  local bags = { B.Bag_1 or 1, B.Bag_2 or 2, B.Bag_3 or 3, B.Bag_4 or 4, B.ReagentBag }
  local slots = {}
  for i = 1, REAGENT_SLOT do
    local bag = bags[i]
    if bag then
      local inv = C_Container.ContainerIDToInventoryID and C_Container.ContainerIDToInventoryID(bag)
      local id = inv and GetInventoryItemID("player", inv)
      local size = C_Container.GetContainerNumSlots(bag) or 0
      slots[i] = { id = id, size = id and size or 0 }
      RememberSize(id, size)
    end
  end
  slots[0] = { size = C_Container.GetContainerNumSlots(B.Backpack or 0) or 16 }
  me.bagSlots = slots
end

function ns.ScanBankTabs()
  if ns.demo then return end
  local me = ns.me
  if not me or not C_Bank or not Enum.BankType then return end
  local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabData, Enum.BankType.Character)
  if ok and type(tabs) == "table" then me.bankTabs = #tabs end
  if C_Bank.CanPurchaseBankTab then
    local ok2, can = pcall(C_Bank.CanPurchaseBankTab, Enum.BankType.Character)
    if ok2 then me.canBuyTab = can and true or false end
  end
  if C_Bank.FetchNextPurchasableBankTabData then
    local ok3, nextTab = pcall(C_Bank.FetchNextPurchasableBankTabData, Enum.BankType.Character)
    me.nextTabCost = ok3 and type(nextTab) == "table" and nextTab.tabCost or nil
  end
end

-- Equipped bags of characters filled in from Syndicator
function ns.ImportBagSlotsFromSyndicator(c, data)
  local info = data and data.containerInfo and data.containerInfo.bags
  if type(info) ~= "table" then return end
  local slots = {}
  for i = 1, REAGENT_SLOT do
    local e = info[i]
    local id = type(e) == "table" and e.itemID or nil
    local contents = data.bags and data.bags[i + 1]
    local size = id and type(contents) == "table" and #contents or 0
    slots[i] = { id = id, size = size }
    RememberSize(id, size)
  end
  local backpack = data.bags and data.bags[1]
  slots[0] = { size = type(backpack) == "table" and #backpack or 16 }
  c.bagSlots = slots
end

---------------------------------------------------------------------------
-- Advice: which spare bag goes into which bag slot
---------------------------------------------------------------------------
local function IsStorageChar(key)
  for _, v in pairs(ns.db.rules.cat) do if v == key then return true end end
  for _, v in pairs(ns.db.rules.item) do if v == key then return true end end
  return key == ns.SellChar()
end
ns.IsStorageChar = IsStorageChar

-- Returns moves, emptySlots
--   moves: { { bag, size, from, bucket, to, slot, replaces, oldSize }, ... } best first
--   emptySlots: { { key, slot }, ... } empty bag slots no spare bag can fill
function ns.BagAdvice()
  local chars = ns.SortedChars(true, false, true)

  -- every normal bag slot of every character, bankers first, smallest first
  local slots = {}
  for _, key in ipairs(chars) do
    local c = ns.db.chars[key]
    if c.bagSlots then
      for i = 1, BAG_SLOTS do
        local s = c.bagSlots[i]
        local kind = s and s.id and ns.BagKind(s.id)
        if s and kind ~= "special" and kind ~= "reagent" then
          slots[#slots + 1] = { key = key, slot = i, size = s.id and s.size or 0, id = s.id, prio = IsStorageChar(key) and 0 or 1 }
        end
      end
    end
  end

  -- spare general bags lying in bags, bank or mail
  local spare = {}
  for _, key in ipairs(chars) do
    local c = ns.db.chars[key]
    for _, bucket in ipairs(ns.BUCKETS) do
      for id, n in pairs(c[bucket] or {}) do
        if ns.BagKind(id) == "bag" then
          local size = ns.BagSize(id)
          if size then
            for _ = 1, math.min(n, 20) do
              spare[#spare + 1] = { id = id, size = size, holder = key, bucket = bucket, bound = ns.IsBound(c, id, bucket) }
            end
          end
        end
      end
    end
  end

  local function SortSlots()
    table.sort(slots, function(a, b)
      if a.prio ~= b.prio then return a.prio < b.prio end
      if a.size ~= b.size then return a.size < b.size end
      if a.key ~= b.key then return a.key < b.key end
      return a.slot < b.slot
    end)
  end

  local moves = {}
  local guard = 0
  while #spare > 0 and guard < 200 do
    guard = guard + 1
    table.sort(spare, function(a, b) return a.size > b.size end)
    local bag = table.remove(spare, 1)
    SortSlots()
    -- best target: first slot (bankers first, smallest first) the bag improves;
    -- a soulbound bag can only go on the character holding it
    local target
    for _, s in ipairs(slots) do
      if s.size < bag.size and (not bag.bound or s.key == bag.holder) then target = s; break end
    end
    if target then
      moves[#moves + 1] = { bag = bag.id, size = bag.size, from = bag.holder, bucket = bag.bucket, to = target.key,
        slot = target.slot, replaces = target.id, oldSize = target.size, freed = bag.freed }
      if target.id then
        -- the bag taken out becomes a spare for someone with an even smaller slot
        spare[#spare + 1] = { id = target.id, size = target.size, holder = target.key, bucket = "bags", bound = false, freed = true }
      end
      target.id, target.size = bag.id, bag.size
    end
  end

  local empty = {}
  for _, s in ipairs(slots) do
    if not s.id then empty[#empty + 1] = { key = s.key, slot = s.slot } end
  end
  return moves, empty
end

-- Short advice per character for the Space tab
function ns.SpaceAdvice(key)
  local c = ns.db.chars[key]
  local notes = {}
  if c.bagSpace and c.bagSpace.free < 5 then notes[#notes + 1] = "|cffff5050bags almost full|r" end
  if c.bankSpace and c.bankSpace.free < 10 then
    notes[#notes + 1] = c.canBuyTab and "|cffffa040bank full: buy a bank tab|r" or "|cffffa040bank almost full|r"
  end
  return table.concat(notes, " · ")
end

ns.On("READY", function()
  ns.ScanEquippedBags()
end)
