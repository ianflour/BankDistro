-- BankDistro: item tooltip lines (counts per character + home)
local ADDON, ns = ...

local function CharName(key)
  local c = ns.db.chars[key]
  if not c then return key end
  if c.isGuild then return "|cff40ff40<" .. c.name .. ">|r" end
  local color = c.class and C_ClassColor and C_ClassColor.GetClassColor(c.class)
  local name = c.name
  if c.realm ~= ns.me.realm then name = name .. "-" .. c.realm end
  return color and color:WrapTextInColorCode(name) or name
end
ns.TooltipCharName = CharName


-- Syndicator already lists counts per character in its own tooltip block
local function SyndicatorShowsCounts()
  local cfg = _G.SYNDICATOR_CONFIG
  return _G.Syndicator ~= nil and type(cfg) == "table" and cfg.show_inventory_tooltips ~= false
end

-- Syndicator set to show its block only while Shift is held, and Shift isn't held:
-- the home lines then wait for Shift too.
local function SyndicatorWaitsForShift()
  local cfg = _G.SYNDICATOR_CONFIG
  return SyndicatorShowsCounts() and cfg.show_tooltips_on_shift == true and not (IsShiftKeyDown and IsShiftKeyDown())
end

-- Characters holding an item outside its home that could actually send it (not soulbound)
local function MovableKeys(agg, home)
  local keys = {}
  if not agg or not home then return keys end
  for key, cc in pairs(agg.counts) do
    local c = ns.db.chars[key]
    if key ~= home and c and not c.ignoreSource
      and ((cc.bags > 0 and not ns.IsBound(c, agg.id, "bags")) or (cc.bank > 0 and not ns.IsBound(c, agg.id, "bank"))) then
      keys[#keys + 1] = key
    end
  end
  return keys
end

local function Plain(text)
  return (text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Syndicator's block in this tooltip: its "Inventory  Total: N" line and its character lines.
-- Returns nil when it isn't there.
local function SyndicatorBlock(tooltip)
  local locales = _G.Syndicator and _G.Syndicator.Locales
  if not (SyndicatorShowsCounts() and locales and locales.INVENTORY and tooltip.GetName and tooltip.NumLines) then return nil end
  local name = tooltip:GetName()
  if not name then return nil end
  local function Line(i)
    local left, right = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
    local text = left and left:GetText()
    if issecretvalue and text and issecretvalue(text) then return nil end
    return text, right
  end
  local header
  for i = tooltip:NumLines(), 1, -1 do
    local text, right = Line(i)
    if text == locales.INVENTORY and right and right:IsShown() then header = i; break end
  end
  if not header then return nil end
  local chars = {}
  local function Take(i)
    local text, right = Line(i)
    if not (text and text:sub(1, 2) == "  " and right) then return false end
    chars[#chars + 1] = { name = Plain(text), right = right }
    return true
  end
  local i = header + 1
  while i <= tooltip:NumLines() and Take(i) do i = i + 1 end
  i = header - 1
  while i >= 1 and Take(i) do i = i - 1 end
  return { header = select(2, Line(header)), chars = chars }
end
ns.SyndicatorBlock = SyndicatorBlock

-- Puts the home and the "send it home" marks into Syndicator's block. Returns the
-- characters it couldn't find a line for.
local function MergeIntoSyndicator(block, id, home, movable)
  local right = home and ("Home: " .. CharName(home)) or (ns.IsExcluded(id) and "|cff808080not distributed|r") or nil
  if right then
    block.header:SetText(right .. "  |cff808080·|r  " .. (block.header:GetText() or ""))
  end
  local missed = {}
  for _, key in ipairs(movable) do
    local c = ns.db.chars[key]
    local hit
    for _, line in ipairs(block.chars) do
      if c and (line.name == c.name or line.name == key or line.name:sub(1, #c.name + 1) == c.name .. "-") then
        hit = line
        break
      end
    end
    if hit then
      hit.right:SetText((hit.right:GetText() or "") .. "  |cffff9933→ home|r")
    else
      missed[#missed + 1] = key
    end
  end
  return missed
end

function ns.AddTooltipLines(tooltip, id)
  if not ns.db or not ns.me then return end
  local agg = ns.Aggregate()[id]
  local home = ns.GetHome(id)
  local uses = ns.ItemUses and ns.ItemUses(id)
  local teaches = ns.RecipeForItem and ns.RecipeForItem(id)
  local madeBy = ns.RecipesForProduct and ns.RecipesForProduct(id)
  if not home and not uses and not teaches and not madeBy and (not agg or SyndicatorShowsCounts()) then return end

  local movable = MovableKeys(agg, home)
  local block = SyndicatorBlock(tooltip)
  local waiting = not block and SyndicatorWaitsForShift()
  local resized = false
  if block then
    -- home and "send it home" go into Syndicator's own lines
    movable = MergeIntoSyndicator(block, id, home, movable)
    resized = true
  elseif not waiting then
    -- one header line: addon name + home
    local right = home and ("Home: " .. CharName(home)) or (ns.IsExcluded(id) and "|cff808080not distributed|r") or "|cff808080no home|r"
    tooltip:AddDoubleLine("|cff4fb3ffBankDistro|r", right, 1, 1, 1, 0.25, 1, 0.25)
  end

  -- counts per character, only when Syndicator isn't showing them already
  if agg and not SyndicatorShowsCounts() then
    local keys = {}
    for key in pairs(agg.counts) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return agg.counts[a].total > agg.counts[b].total end)
    for _, key in ipairs(keys) do
      local cc = agg.counts[key]
      local parts = {}
      for _, b in ipairs(ns.BUCKETS) do
        if cc[b] > 0 then parts[#parts + 1] = ns.BUCKET_LABEL[b] .. " " .. cc[b] end
      end
      tooltip:AddDoubleLine("  " .. CharName(key), table.concat(parts, ", "), 1, 1, 1, 0.8, 0.8, 0.8)
    end
  end

  if #movable > 0 and not waiting then
    tooltip:AddLine("Should go to " .. CharName(home) .. " (see Plan)", 1, 0.6, 0.2)
  end

  -- professions that craft with it, on one line; yours in white
  if uses then
    local parts = {}
    for i, u in ipairs(uses) do
      if i > 4 then parts[#parts + 1] = ("+%d"):format(#uses - 4); break end
      local yours = #ns.CharsWithSkill(u.skill) > 0
      parts[#parts + 1] = (yours and "|cffffffff" or "|cff808080") .. u.name .. "|r |cff808080" .. u.n .. "|r"
    end
    tooltip:AddLine("|cffffd100Used by:|r " .. table.concat(parts, ", "), 1, 1, 1, true)
    if ns.HomeLacksProfession(id) then
      tooltip:AddLine("Its home has none of these professions.", 1, 0.6, 0.2)
    end
  end

  if teaches then ns.AddRecipeLines(tooltip, teaches) end

  if madeBy then
    local crafters, seen = {}, {}
    for _, spell in ipairs(madeBy) do
      for _, key in ipairs(ns.RecipeStatus(spell).known) do
        if not seen[key] then seen[key] = true; crafters[#crafters + 1] = CharName(key) end
      end
    end
    if #crafters > 0 then tooltip:AddLine("|cffffd100Crafted by:|r " .. table.concat(crafters, ", "), 1, 1, 1, true) end
  end

  -- changed text in lines already shown: let the tooltip fit it
  if resized and tooltip.Show then tooltip:Show() end
end

-- Lines for a recipe item: what it teaches and which of your characters know it / can learn it
function ns.AddRecipeLines(tooltip, spell)
  local st = ns.RecipeStatus(spell)
  if not st then return end
  local prof = ns.SKILL_NAMES[st.skill] or ("Skill " .. st.skill)
  tooltip:AddLine(("|cffffd100Teaches:|r %s |cff808080(%s %d)|r"):format(ns.RecipeName(spell), prof, st.min), 1, 1, 1, true)
  local parts = {}
  local function Names(list)
    local t = {}
    for _, k in ipairs(list) do t[#t + 1] = CharName(k) end
    return table.concat(t, ", ")
  end
  if #st.known > 0 then parts[#parts + 1] = "|cff808080known:|r " .. Names(st.known) end
  if #st.canLearn > 0 then parts[#parts + 1] = "|cff40ff40can learn:|r " .. Names(st.canLearn) end
  for _, t in ipairs(st.tooLow) do parts[#parts + 1] = ("|cffffa040%s %d/%d|r"):format(CharName(t.key), t.rank, st.min) end
  if #parts == 0 then parts[1] = "|cff808080none of yours has " .. prof .. "|r" end
  tooltip:AddLine("  " .. table.concat(parts, "  ·  "), 1, 1, 1, true)
end

local function OnTooltipItem(tooltip, data)
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
  if not ns.db or not ns.db.ui.tooltip then return end
  local id = data and data.id
  if not id or (issecretvalue and issecretvalue(id)) or type(id) ~= "number" then return end
  ns.AddTooltipLines(tooltip, id)
end

-- Registered at login, after Syndicator (which registers when it loads), so its lines
-- are already in the tooltip when these run and the home can go into them.
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
  local login = CreateFrame("Frame")
  login:RegisterEvent("PLAYER_LOGIN")
  login:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipItem)
  end)
end
