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

-- Characters holding an item outside its home that could actually send it (not soulbound)
local function MovableElsewhere(agg, home)
  if not agg or not home then return false end
  for key, cc in pairs(agg.counts) do
    local c = ns.db.chars[key]
    if key ~= home and c and not c.ignoreSource
      and ((cc.bags > 0 and not ns.IsBound(c, agg.id, "bags")) or (cc.bank > 0 and not ns.IsBound(c, agg.id, "bank"))) then
      return true
    end
  end
  return false
end

function ns.AddTooltipLines(tooltip, id)
  if not ns.db or not ns.me then return end
  local agg = ns.Aggregate()[id]
  local home = ns.GetHome(id)
  local uses = ns.ItemUses and ns.ItemUses(id)
  local teaches = ns.RecipeForItem and ns.RecipeForItem(id)
  local madeBy = ns.RecipesForProduct and ns.RecipesForProduct(id)
  if not home and not uses and not teaches and not madeBy and (not agg or SyndicatorShowsCounts()) then return end

  -- one header line: addon name + home
  local right = home and ("Home: " .. CharName(home)) or (ns.IsExcluded(id) and "|cff808080not distributed|r") or "|cff808080no home|r"
  tooltip:AddDoubleLine("|cff4fb3ffBankDistro|r", right, 1, 1, 1, 0.25, 1, 0.25)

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

  if MovableElsewhere(agg, home) then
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

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipItem)
end
