-- BankDistro: ordered rules. Checked top-down, first match wins, after item exceptions and
-- before category homes:
--   { to = charKey, cat = "7:9" | "7" | nil, bind = "boe" | "none" | nil, minQ = 0..5 | nil,
--     minIlvl = n | nil, maxIlvl = n | nil, off = true | nil }
-- e.g. "Bind-on-equip gear, Uncommon or better » auction character", "Herbs » alchemist".
local ADDON, ns = ...

ns.RULE_BIND = { boe = "binds when equipped", none = "doesn't bind" }

---------------------------------------------------------------------------
-- What rules look at: quality, item level and binding (cached per item ID once the client knows them)
---------------------------------------------------------------------------
local props = {}
function ns.ItemProps(id)
  local p = props[id]
  if p then return p end
  local name, _, quality, itemLevel, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(id)
  if not name then
    ns.RequestItem(id) -- rules match once the data arrives
    return nil
  end
  p = { q = quality or 1, ilvl = itemLevel or 0, bind = bindType or 0 }
  props[id] = p
  return p
end

local function Matches(r, id)
  if r.off or not ns.db.chars[r.to] then return false end
  if r.cat then
    local key, classKey = ns.ItemCategory(id)
    if not key or (key ~= r.cat and classKey ~= r.cat) then return false end
  end
  if r.bind or r.minQ or r.minIlvl or r.maxIlvl then
    local p = ns.ItemProps(id)
    if not p then return false end
    if r.bind == "boe" and p.bind ~= 2 and p.bind ~= 3 then return false end -- BoE, bind on use
    if r.bind == "none" and p.bind ~= 0 then return false end
    if r.minQ and p.q < r.minQ then return false end
    if r.minIlvl and p.ilvl < r.minIlvl then return false end
    if r.maxIlvl and p.ilvl > r.maxIlvl then return false end
  end
  return true
end

-- The home the first matching rule gives this item: charKey, rule index
function ns.MatchRule(id)
  local list = ns.db.rules.list
  for i = 1, #list do
    if Matches(list[i], id) then return list[i].to, i end
  end
end

---------------------------------------------------------------------------
-- Describing rules
---------------------------------------------------------------------------
local function QualityName(q)
  local label = _G["ITEM_QUALITY" .. q .. "_DESC"] or ("Quality " .. q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and c.hex and (c.hex .. label .. "|r") or label
end
ns.QualityName = QualityName

-- "Herb · Uncommon+ · binds when equipped · item level 20-40"
function ns.RuleConditions(r)
  local parts = {}
  if r.cat then
    local label, parent = ns.CategoryName(r.cat)
    parts[#parts + 1] = parent and (parent .. " » " .. label) or (r.cat:find(":") and label or ("all " .. label))
  else
    parts[#parts + 1] = "any item"
  end
  if r.minQ then parts[#parts + 1] = QualityName(r.minQ) .. " or better" end
  if r.bind then parts[#parts + 1] = ns.RULE_BIND[r.bind] end
  if r.minIlvl and r.maxIlvl then parts[#parts + 1] = ("item level %d-%d"):format(r.minIlvl, r.maxIlvl)
  elseif r.minIlvl then parts[#parts + 1] = ("item level %d+"):format(r.minIlvl)
  elseif r.maxIlvl then parts[#parts + 1] = ("item level up to %d"):format(r.maxIlvl) end
  return table.concat(parts, " · ")
end

---------------------------------------------------------------------------
-- Editing
---------------------------------------------------------------------------
function ns.SaveRule(rule, index)
  local list = ns.db.rules.list
  if index and list[index] then list[index] = rule else list[#list + 1] = rule end
  ns.Changed()
end

function ns.DeleteRule(index)
  table.remove(ns.db.rules.list, index)
  ns.Changed()
end

function ns.MoveRule(index, delta)
  local list = ns.db.rules.list
  local j = index + delta
  if not list[index] or not list[j] then return end
  list[index], list[j] = list[j], list[index]
  ns.Changed()
end

function ns.ToggleRule(index)
  local r = ns.db.rules.list[index]
  if not r then return end
  r.off = not r.off or nil
  ns.Changed()
end

-- How many items each rule currently decides (for the rule list)
function ns.RuleCounts()
  local counts = {}
  if not ns.db.rules.list[1] then return counts end
  for id in pairs(ns.Aggregate()) do
    if not ns.IsExcluded(id) and not ns.db.rules.item[id] then
      local _, i = ns.MatchRule(id)
      if i then counts[i] = (counts[i] or 0) + 1 end
    end
  end
  return counts
end
