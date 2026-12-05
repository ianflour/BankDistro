-- BankDistro: demo mode for screenshots (/bd demo).
-- Swaps in made-up characters and items. Your real data is set aside untouched and comes back
-- when demo mode ends (/bd demo again, or /reload). Nothing is scanned or sent while it is on.
local ADDON, ns = ...

local DAY = 86400
local saved -- { db, me, meKey } while demo mode is on

-- Demo characters: name, class, level, gold, professions {skillLine = rank}
local CHARS = {
  { key = "main",   name = "Aria Stormvale",   class = "WARRIOR", level = 60, gold = 1245, profs = { [186] = 300, [393] = 285 } },
  { key = "cloth",  name = "Bram Threadwell",  class = "MAGE",    level = 35, gold = 212,  profs = { [197] = 300, [333] = 300 } },
  { key = "ore",    name = "Mira Ironvault",   class = "PALADIN", level = 30, gold = 87,   profs = { [164] = 300, [202] = 260 } },
  { key = "herb",   name = "Fenn Mossbrook",   class = "DRUID",   level = 25, gold = 54,   profs = { [171] = 300, [182] = 150 } },
  { key = "seller", name = "Lia Goldleaf",     class = "ROGUE",   level = 20, gold = 3410, profs = { [165] = 225, [185] = 300 } },
}

-- Items per character: { bags = {id = n}, bank = {id = n}, mail = {id = n} }
local ITEMS = {
  main = {
    bags = { [14047] = 120, [12359] = 40, [13463] = 18, [8170] = 60, [16204] = 12, [10620] = 35, [14046] = 2, [7076] = 6 },
    bank = { [4338] = 80, [13465] = 9, [12365] = 40 },
  },
  cloth = {
    bags = { [14048] = 24 },
    bank = { [2589] = 160, [2592] = 120, [4306] = 140, [4338] = 220, [14047] = 380, [14256] = 6, [10940] = 85, [11083] = 40,
             [11137] = 52, [11176] = 64, [16204] = 140, [16203] = 18, [14344] = 9 },
  },
  ore = {
    bank = { [2770] = 60, [2772] = 40, [3858] = 120, [10620] = 160, [12359] = 90, [3860] = 60, [3575] = 40, [12365] = 120,
             [7912] = 80, [12360] = 3, [7068] = 14, [7078] = 4 },
  },
  herb = {
    bags = { [13468] = 1 },
    bank = { [2447] = 40, [765] = 60, [3356] = 25, [8838] = 30, [13463] = 80, [13465] = 22, [13466] = 34, [13464] = 45 },
  },
  seller = {
    bags = { [2589] = 40 },
    bank = { [2318] = 60, [2319] = 80, [4234] = 120, [4304] = 140, [8170] = 200, [8171] = 6, [6291] = 40, [6289] = 35,
             [12037] = 60, [2678] = 20, [4500] = 1 },
  },
}

-- Category homes
local HOMES = {
  ["7:5"] = "cloth", ["7:12"] = "cloth",
  ["7:7"] = "ore", ["7:10"] = "ore",
  ["7:9"] = "herb",
  ["7:6"] = "seller", ["7:8"] = "seller",
}

-- Equipped bags: { itemID, slots } per bag slot (nil = empty slot)
local BAGS = {
  main   = { { 14046, 14 }, { 14046, 14 }, { 14046, 14 }, { 14046, 14 } },
  cloth  = { { 14046, 14 }, { 10050, 12 }, { 10050, 12 }, { 4238, 6 } },
  ore    = { { 10050, 12 }, { 4245, 8 }, { 4238, 6 }, { 4238, 6 } },
  herb   = { { 4245, 8 }, { 4238, 6 } },
  seller = { { 14046, 14 }, { 14046, 14 }, { 10050, 12 }, { 10050, 12 } },
}
local BAG_SIZES = { [14046] = 14, [10050] = 12, [4245] = 8, [4238] = 6, [4500] = 16 }

local function Space(free, total) return { free = free, total = total } end

-- Slot layouts for the bag viewer: stacks of 20 laid out in order, with a few gaps
local function DemoLayout(counts, containers)
  local stacks = {}
  local ids = {}
  for id in pairs(counts) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local n = counts[id]
    while n > 0 do
      local s = math.min(n, 20)
      stacks[#stacks + 1] = ns.PackSlot(id, s)
      n = n - s
    end
  end
  local layout, k = {}, 1
  for _, c in ipairs(containers) do
    local slots = { bag = c[1], size = c[2], name = c[3] }
    for s = 1, c[2] do
      if stacks[k] and (s % 7 ~= 0) then slots[s] = stacks[k]; k = k + 1 end
    end
    layout[#layout + 1] = slots
  end
  return layout
end

local function Build()
  local real = ns.me
  local db = ns.NewDB()
  local realm = real.realm
  local faction = real.faction or "Alliance"
  local now = time()
  local keys = {}

  for _, def in ipairs(CHARS) do
    local key = ns.CharKey(def.name, realm)
    keys[def.key] = key
    local items = ITEMS[def.key] or {}
    local c = {
      name = def.name, realm = realm, realmDisplay = real.realmDisplay, class = def.class, faction = faction,
      level = def.level, money = def.gold * 10000 + 4321, profs = def.profs, profsScanned = now,
      bags = CopyTable(items.bags or {}), bank = CopyTable(items.bank or {}), mail = CopyTable(items.mail or {}),
      boundBags = {}, boundBank = {},
      bagsScanned = now - 300, bankScanned = now - 2 * DAY, mailScanned = now - DAY,
      recipes = {}, recipesScanned = {},
    }
    -- equipped bags
    c.bagSlots = { [0] = { size = 16 } }
    local bagTotal = 16
    for i = 1, 4 do
      local b = BAGS[def.key] and BAGS[def.key][i]
      c.bagSlots[i] = b and { id = b[1], size = b[2] } or { size = 0 }
      bagTotal = bagTotal + (b and b[2] or 0)
    end
    c.bagSlots[5] = { size = 0 }
    local bagList = { { 0, 16 } }
    for i = 1, 4 do if c.bagSlots[i].size > 0 then bagList[#bagList + 1] = { i, c.bagSlots[i].size } end end
    local first = Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1 or 6
    c.layout = { bags = DemoLayout(c.bags, bagList), bank = DemoLayout(c.bank, { { first, 98 }, { first + 1, 98 } }) }
    c.bagSpace = Space(def.key == "main" and 9 or 30, bagTotal)
    -- known recipes: everything comfortably below the character's skill
    for skill, rank in pairs(def.profs) do
      for _, spell in ipairs(ns.RecipesForSkill(skill)) do
        local r = ns.Recipe(spell)
        if r[2] <= rank - 40 then c.recipes[spell] = true end
      end
      c.recipesScanned[skill] = now - DAY
    end
    db.chars[key] = c
  end

  -- a few story details: a full bank, a stale bank, expiring mail, a spare bag
  local cloth, ore, herb, seller = db.chars[keys.cloth], db.chars[keys.ore], db.chars[keys.herb], db.chars[keys.seller]
  cloth.bankSpace, cloth.bankTabs, cloth.canBuyTab = Space(4, 196), 2, true
  ore.bankSpace, ore.bankTabs = Space(41, 98), 1
  herb.bankSpace, herb.bankTabs, herb.bankScanned = Space(60, 98), 1, now - 9 * DAY
  seller.bankSpace, seller.bankTabs = Space(25, 98), 1
  db.chars[keys.main].bankSpace, db.chars[keys.main].bankTabs = Space(70, 98), 1
  -- letters: one about to expire (pop-up range), one to send around this week, one fresh
  local main = db.chars[keys.main]
  local function Letter(c, from, subject, days, items, money)
    c.letters = c.letters or {}
    table.insert(c.letters, { from = from, subject = subject, exp = now + days * DAY, items = items, money = money, canReply = true })
    for id, n in pairs(items) do c.mail[id] = (c.mail[id] or 0) + n end
    if not c.mailExpiry or now + days * DAY < c.mailExpiry then c.mailExpiry = now + days * DAY end
  end
  Letter(cloth, main.name, "Cloth", 1.6, { [4306] = 40, [4338] = 20 })
  Letter(ore, main.name, "Bars", 5.2, { [2840] = 20, [3576] = 10 })
  Letter(herb, "Auction House", "Auction won: Swiftthistle", 4.5, { [2452] = 12 })
  Letter(main, seller.name, "Gold", 26, {}, 1250000)
  db.mailLog = {
    { t = now - 3 * DAY, kind = "sent", from = keys.main, to = cloth.name, toKey = keys.cloth, subject = "Cloth", items = { [4306] = 40, [4338] = 20 } },
    { t = now - 2 * DAY, kind = "sent", from = keys.herb, to = main.name, toKey = keys.main, subject = "Herbs", items = { [3820] = 20, [2453] = 15 } },
    { t = now - DAY, kind = "returned", from = keys.ore, to = main.name, toKey = keys.main, subject = "Bars", items = { [2841] = 10 } },
    { t = now - 3600, kind = "sent", from = keys.seller, to = main.name, toKey = keys.main, subject = "Gold", items = {}, money = 1250000 },
  }
  db.chars[keys.main].bagsScanned = now

  -- recipe items lying around: two learnable patterns on the seller's bank
  local added = 0
  for _, skill in ipairs({ 197, 164 }) do
    for _, spell in ipairs(ns.RecipesForSkill(skill)) do
      local r = ns.Recipe(spell)
      if r[4] > 0 and r[2] >= 250 and r[2] <= 300 and added < 4 then
        seller.bank[r[4]] = 1
        added = added + 1
        break
      end
    end
  end

  -- a guild bank with shared consumables and some materials
  local gkey = ns.GuildKey("Stormvale Traders", realm)
  db.chars[gkey] = {
    name = "Stormvale Traders", realm = realm, faction = faction, isGuild = true, ignoreSource = true,
    bags = {}, mail = {}, boundBags = {}, boundBank = {},
    bank = { [13446] = 40, [13444] = 25, [3928] = 60, [14047] = 200, [12359] = 60, [13463] = 30, [8170] = 80, [16204] = 35 },
    bankSpace = Space(150, 294), bankTabs = 3, bankScanned = now - DAY, money = 2350 * 10000,
  }
  db.chars[gkey].layout = { bank = DemoLayout(db.chars[gkey].bank, { { 1, 98, "Consumables" }, { 2, 98, "Materials" }, { 3, 98, "Spare" } }) }

  for cat, who in pairs(HOMES) do db.rules.cat[cat] = keys[who] end
  db.rules.skipCat["0"] = true -- consumables stay where they are (Exclude tab)
  db.ui = CopyTable(ns.db.ui)       -- keep the real window position, tab and options
  db.ui.hiddenChars = {}
  db.ui.sellChar = keys.seller
  db.rules.cap[2589] = 100          -- keep at most 100 Linen Cloth
  db.ui.autoSend = false
  db.ui.goldChar, db.ui.goldReserve = keys.main, 500000 -- everyone keeps 50 gold, the rest goes to the main
  -- a rule and a hold amount for the Rules & holds view
  db.rules.list = { { to = keys.seller, bind = "boe", minQ = 2 } } -- BoE greens and better: auction character
  db.rules.hold[keys.main] = { [14047] = 40 }                       -- the main keeps 40 Runecloth for bandages
  for id, n in pairs(BAG_SIZES) do db.items[id] = { slots = n } end

  return db, keys.main
end

function ns.StartDemo()
  if ns.demo or not ns.me then return end
  saved = { db = ns.db, me = ns.me, meKey = ns.meKey }
  local db, meKey = Build()
  ns.demo = true
  ns.db, ns.meKey, ns.me = db, meKey, db.chars[meKey]
  -- ask the client for every item name and icon up front
  for _, c in pairs(db.chars) do
    for _, b in ipairs(ns.BUCKETS) do
      for id in pairs(c[b]) do ns.ItemName(id) end
    end
  end
  if ns.HideHelpers then ns.HideHelpers() end
  ns.Print("|cffffd100Demo mode on.|r Made-up characters for screenshots; your data is untouched. Type /bd demo again to leave.")
  ns.Changed()
  if ns.UI and ns.UI.Show then ns.UI.Show() end
end

function ns.StopDemo()
  if not ns.demo then return end
  -- carry window position / tab changes back into the real settings
  local ui = ns.db.ui
  saved.db.ui.point, saved.db.ui.tab = ui.point, ui.tab
  ns.db, ns.me, ns.meKey = saved.db, saved.me, saved.meKey
  saved = nil
  ns.demo = false
  ns.Print("Demo mode off. Your own characters are back.")
  ns.Changed()
end

function ns.ToggleDemo()
  if ns.demo then ns.StopDemo() else ns.StartDemo() end
end
