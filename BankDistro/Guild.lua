-- BankDistro: guild banks. Each guild bank you open is stored like an extra character
-- (ns.db.chars["Guild:<name>-<realm>"] with isGuild = true): it shows up in every count, column and
-- tooltip, but it is never offered as a home and never asked to send anything (mail can't reach it).
local ADDON, ns = ...

local SLOTS_PER_TAB = _G.MAX_GUILDBANK_SLOTS_PER_TAB or 98

function ns.GuildKey(name, realm) return "Guild:" .. name .. "-" .. realm end

local function GuildEntry()
  local name = GetGuildInfo and GetGuildInfo("player")
  if not name or name == "" or not ns.me then return nil end
  local key = ns.GuildKey(name, ns.me.realm)
  local g = ns.db.chars[key]
  if not g then
    g = { bags = {}, bank = {}, mail = {}, boundBags = {}, boundBank = {} }
    ns.db.chars[key] = g
  end
  g.name, g.realm, g.realmDisplay = name, ns.me.realm, ns.me.realmDisplay
  g.faction = ns.me.faction
  g.isGuild, g.ignoreSource = true, true
  return key, g
end

local open = false

-- Read every tab the player may view. Tabs answer QueryGuildBankTab one by one, so this runs again
-- (debounced) on each GUILDBANKBAGSLOTS_CHANGED until everything has arrived.
local function Scan()
  if ns.demo or not open then return end
  local key, g = GuildEntry()
  if not key then return end
  local counts, free, total, tabs = {}, 0, 0, 0
  local layout = {}
  for tab = 1, (GetNumGuildBankTabs and GetNumGuildBankTabs() or 0) do
    local tabName, _, isViewable = GetGuildBankTabInfo(tab)
    if isViewable then
      tabs = tabs + 1
      total = total + SLOTS_PER_TAB
      local slots = { bag = tab, size = SLOTS_PER_TAB, name = tabName }
      layout[#layout + 1] = slots
      for slot = 1, SLOTS_PER_TAB do
        local link = GetGuildBankItemLink(tab, slot)
        local id = link and C_Item.GetItemInfoInstant(link)
        if id then
          local _, count, _, _, quality = GetGuildBankItemInfo(tab, slot)
          slots[slot] = ns.PackSlot(id, count)
          if not ns.IsIgnoredItem(id, link) then
            counts[id] = (counts[id] or 0) + (count or 1)
            ns.RememberItem(id, link, quality)
          end
        else
          free = free + 1
        end
      end
    end
  end
  g.bank = counts
  g.layout = { bank = layout }
  g.bankSpace = total > 0 and { free = free, total = total } or nil
  g.bankTabs = tabs
  g.money = GetGuildBankMoney and GetGuildBankMoney() or g.money
  g.bankScanned = time()
  g.bankSource = nil
  ns.Changed()
end

local pending
local function ScanSoon()
  if pending then return end
  pending = true
  C_Timer.After(0.6, function() pending = false; Scan() end)
end

local function QueryAllTabs()
  if not GetNumGuildBankTabs then return end
  local current = GetCurrentGuildBankTab and GetCurrentGuildBankTab()
  for tab = 1, GetNumGuildBankTabs() do
    local _, _, isViewable = GetGuildBankTabInfo(tab)
    if isViewable and tab ~= current then QueryGuildBankTab(tab) end
  end
  if current then QueryGuildBankTab(current) end -- keep the tab the player is looking at selected
end

local GUILD_BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
local OPEN_EVENTS = { "GUILDBANKBAGSLOTS_CHANGED", "GUILDBANK_UPDATE_TABS", "GUILDBANK_UPDATE_MONEY" }

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
ev:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
ev:SetScript("OnEvent", function(_, event, kind)
  if ns.demo or not ns.me then return end
  if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
    if kind ~= GUILD_BANKER then return end
    open = true
    for _, e in ipairs(OPEN_EVENTS) do ev:RegisterEvent(e) end -- only listen while the guild bank is open
    QueryAllTabs()
    ScanSoon()
  elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
    if kind ~= GUILD_BANKER then return end
    open = false
    for _, e in ipairs(OPEN_EVENTS) do ev:UnregisterEvent(e) end
  else
    ScanSoon()
  end
end)

-- Guild banks Syndicator saw that BankDistro hasn't opened itself yet
function ns.ImportGuildsFromSyndicator(force)
  local api = _G.Syndicator and _G.Syndicator.API
  if not (api and api.GetAllGuilds and api.GetByGuildFullName) then return 0 end
  local ok, names = pcall(api.GetAllGuilds)
  if not ok or type(names) ~= "table" then return 0 end
  local imported = 0
  for _, full in ipairs(names) do
    local data = api.GetByGuildFullName(full)
    local d = data and data.details
    if d and d.guild and d.realm then
      local realm = d.realm
      local key = ns.GuildKey(d.guild, realm)
      local g = ns.db.chars[key]
      -- your own recordings are newer: only fill in guilds you haven't opened, or refresh imported ones on request
      if not g or not g.bankScanned or (force and g.bankSource) then
        g = g or { bags = {}, bank = {}, mail = {}, boundBags = {}, boundBank = {} }
        g.name, g.realm, g.isGuild, g.ignoreSource = d.guild, realm, true, true
        g.faction = g.faction or d.faction or ns.me.faction
        g.money = data.money
        local counts = {}
        for _, tab in pairs(data.bank or {}) do
          for _, item in pairs(tab.slots or {}) do
            if item.itemID and item.itemCount and not ns.IsIgnoredItem(item.itemID, item.itemLink) then
              counts[item.itemID] = (counts[item.itemID] or 0) + item.itemCount
            end
          end
        end
        g.bank = counts
        g.bankSource = "Syndicator"
        ns.db.chars[key] = g
        imported = imported + 1
      end
    end
  end
  if imported > 0 then ns.Changed() end
  return imported
end

