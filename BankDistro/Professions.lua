-- BankDistro: professions per character + home suggestions
local ADDON, ns = ...

-- skillLine IDs (same in every version of the game)
local SKILL = {
  [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering",
  [182] = "Herbalism", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning",
  [197] = "Tailoring", [185] = "Cooking", [129] = "First Aid", [356] = "Fishing",
  [755] = "Jewelcrafting", [773] = "Inscription", [40] = "Poisons",
}
ns.SKILL_NAMES = SKILL

local BY_NAME = {}
for id, name in pairs(SKILL) do BY_NAME[name] = id end

-- Use the client's own (localized) profession names where the game can tell us
local function LearnName(id, name)
  if not SKILL[id] or type(name) ~= "string" or name == "" or (issecretvalue and issecretvalue(name)) then return end
  SKILL[id] = name
  BY_NAME[name] = id
  if ns.AddProfessionWord then ns.AddProfessionWord(name) end
end

local function LocalizeNames()
  local api = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
  if not api then return end
  for id in pairs(SKILL) do
    local ok, name = pcall(api, id)
    if ok then LearnName(id, name) end
  end
end

-- How much each profession wants a category (3 = crafts with it, 2 = gathers it, 1 = side use).
-- Category keys: "7:x" Trade Goods subclasses, "9:x" Recipe subclasses, "2"/"4" weapons/armor.
local WANTS = {
  [197] = { ["7:5"] = 3, ["9:2"] = 3 },
  [165] = { ["7:6"] = 3, ["9:1"] = 3 },
  [393] = { ["7:6"] = 2 },
  [186] = { ["7:7"] = 2 },
  [164] = { ["7:7"] = 3, ["9:4"] = 3 },
  [202] = { ["7:1"] = 3, ["7:2"] = 3, ["7:3"] = 3, ["7:7"] = 1, ["9:3"] = 3 },
  [182] = { ["7:9"] = 2 },
  [171] = { ["7:9"] = 3, ["9:6"] = 3 },
  [333] = { ["7:12"] = 3, ["9:8"] = 3, ["2"] = 2, ["4"] = 2 },
  [185] = { ["7:8"] = 3, ["9:5"] = 3 },
  [356] = { ["7:8"] = 1, ["9:9"] = 3 },
  [129] = { ["7:5"] = 1, ["9:7"] = 3 },
  [755] = { ["7:4"] = 3, ["9:10"] = 3 },
  [773] = { ["7:16"] = 3, ["9:11"] = 3 },
}

function ns.ScanProfessions()
  if ns.demo then return end
  if not ns.me then return end
  local profs = {}
  if GetProfessions and GetProfessionInfo then
    local a, b, c, d, e = GetProfessions()
    for _, idx in pairs({ a, b, c, d, e }) do
      local name, _, rank, _, _, _, skillLine = GetProfessionInfo(idx)
      if skillLine and SKILL[skillLine] then
        profs[skillLine] = rank or 0
        LearnName(skillLine, name)
      end
    end
  end
  local SI = C_SkillInfo
  if SI and SI.GetNumSkillLines and SI.GetSkillLineInfo then
    -- WoW Forever: the skill list moved to C_SkillInfo (the old globals are gone)
    for i = 1, SI.GetNumSkillLines() or 0 do
      local info = SI.GetSkillLineInfo(i)
      if info and not info.isHeader then
        local id = (info.skillID and SKILL[info.skillID]) and info.skillID or BY_NAME[info.name]
        if id and not profs[id] then profs[id] = info.rank or 0 end
      end
    end
  elseif GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local name, isHeader, _, rank = GetSkillLineInfo(i)
      local id = not isHeader and BY_NAME[name]
      if id and not profs[id] then profs[id] = rank or 0 end
    end
  end
  ns.me.profs = profs
  ns.me.profsScanned = time()
end

-- "Tailoring 150, Enchanting 75"
function ns.ProfessionText(c)
  if not c.profs then return nil end
  local list = {}
  for id, rank in pairs(c.profs) do list[#list + 1] = { SKILL[id] or ("Skill " .. id), rank } end
  table.sort(list, function(x, y) return x[2] > y[2] end)
  local parts = {}
  for _, p in ipairs(list) do parts[#parts + 1] = p[1] .. " " .. p[2] end
  return table.concat(parts, ", ")
end

-- For every category without a home: the same-faction character whose professions want it most.
-- Returns { [categoryKey] = { char = key, prof = "Tailoring" } }
function ns.SuggestHomes(categoryKeys)
  local out = {}
  for _, cat in ipairs(categoryKeys) do
    if not ns.db.rules.cat[cat] then
      local best, bestScore, bestProf = nil, 0, nil
      for key, c in pairs(ns.db.chars) do
        if c.faction == ns.me.faction and c.profs and not ns.IsHidden(key) then
          for skill, rank in pairs(c.profs) do
            local w = WANTS[skill] and WANTS[skill][cat]
            if w then
              local score = w + (rank or 0) / 1000
              if score > bestScore then best, bestScore, bestProf = key, score, SKILL[skill] end
            end
          end
        end
      end
      if best then out[cat] = { char = best, prof = bestProf } end
    end
  end
  return out
end

function ns.KnownProfessionCount()
  local withProfs, total = 0, 0
  for _, c in pairs(ns.db.chars) do
    if c.faction == ns.me.faction and not c.isGuild then
      total = total + 1
      if c.profs then withProfs = withProfs + 1 end
    end
  end
  return withProfs, total
end

---------------------------------------------------------------------------
-- Which professions use an item (Data/Reagents.lua, built from ForeverRecipes)
---------------------------------------------------------------------------
-- Returns a list of { skill, name, min, n } (most recipes first), or nil when nothing crafts with it.
-- ns.REAGENTS holds one packed string per item ("skill,min,n,skill,min,n..."); unpacked once, on use.
local usesCache = {}
function ns.ItemUses(id)
  local cached = usesCache[id]
  if cached ~= nil then return cached or nil end
  local raw = ns.REAGENTS and ns.REAGENTS[id]
  local list = false
  if raw then
    list = {}
    for skill, min, n in raw:gmatch("(%d+),(%d+),(%d+)") do
      skill = tonumber(skill)
      list[#list + 1] = { skill = skill, name = SKILL[skill] or ("Skill " .. skill), min = tonumber(min), n = tonumber(n) }
    end
  end
  usesCache[id] = list
  return list or nil
end

-- Shown characters with a profession, highest rank first: { { key, rank }, ... } (shared, read only)
function ns.CharsWithSkill(skill)
  return ns.Memo("skill" .. skill, function()
    local out = {}
    for key, c in pairs(ns.db.chars) do
      if c.profs and c.profs[skill] and not ns.IsHidden(key) then out[#out + 1] = { key = key, rank = c.profs[skill] } end
    end
    table.sort(out, function(a, b) return a.rank > b.rank end)
    return out
  end)
end

-- True when the item is a reagent but its home has none of the professions that use it
-- (only judged once the home's professions are known).
function ns.HomeLacksProfession(id)
  local uses = ns.ItemUses(id)
  local home = uses and ns.GetHome(id)
  local c = home and ns.db.chars[home]
  if not c or not c.profs then return false end
  for _, u in ipairs(uses) do if c.profs[u.skill] then return false end end
  return true
end

-- Every profession that appears in the reagent data, sorted by name: { { skill, name }, ... }
local reagentProfs
function ns.ReagentProfessions()
  if not reagentProfs then
    local seen = {}
    reagentProfs = {}
    for _, raw in pairs(ns.REAGENTS or {}) do
      for skill in raw:gmatch("(%d+),%d+,%d+") do
        skill = tonumber(skill)
        if not seen[skill] then seen[skill] = true; reagentProfs[#reagentProfs + 1] = { skill = skill } end
      end
    end
  end
  for _, pr in ipairs(reagentProfs) do pr.name = SKILL[pr.skill] or ("Skill " .. pr.skill) end -- names may get localized later
  table.sort(reagentProfs, function(a, b) return a.name < b.name end)
  return reagentProfs
end

---------------------------------------------------------------------------
-- Recipes each character knows (Data/Recipes.lua lists every recipe in Forever)
-- c.recipes = { [spellID] = true }, c.recipesScanned = { [skillLine] = time of the last profession-window read }
---------------------------------------------------------------------------
-- ns.RECIPE_DATA holds one packed string per recipe:
--   "skillLine|requiredSkill|productItemID|recipeItemID|name|reagentID,count,..."
-- ns.Recipe(spell) unpacks it into { skill, min, product, item, name, {reagentID, count, ...} }.
-- Unpacked recipes are kept in a weak cache, so memory stays small however many get looked at.
local unpacked = setmetatable({}, { __mode = "v" })
function ns.Recipe(spell)
  local r = unpacked[spell]
  if r then return r end
  local raw = ns.RECIPE_DATA and ns.RECIPE_DATA[spell]
  if not raw then return nil end
  local skill, min, product, item, name, reag = raw:match("^(%d+)|(%d+)|(%d+)|(%d+)|([^|]*)|(.*)$")
  local reagents = {}
  for v in reag:gmatch("%d+") do reagents[#reagents + 1] = tonumber(v) end
  r = { tonumber(skill), tonumber(min), tonumber(product), tonumber(item), name, reagents }
  unpacked[spell] = r
  return r
end

-- Lookups built once from the packed strings without unpacking every recipe
local byItem, byProduct, bySkill
local function Index()
  if byItem then return end
  byItem, byProduct, bySkill = {}, {}, {}
  for spell, raw in pairs(ns.RECIPE_DATA or {}) do
    local skill, product, item = raw:match("^(%d+)|%d+|(%d+)|(%d+)|")
    skill, product, item = tonumber(skill), tonumber(product), tonumber(item)
    if item > 0 then byItem[item] = spell end
    if product > 0 then
      local list = byProduct[product]
      if not list then list = {}; byProduct[product] = list end
      list[#list + 1] = spell
    end
    local s = bySkill[skill]
    if not s then s = {}; bySkill[skill] = s end
    s[#s + 1] = spell
  end
end

local EMPTY = {}
-- spellID taught by a recipe item (pattern, plans, formula...), or nil
function ns.RecipeForItem(id) Index(); return byItem[id] end
-- spells that create an item, or nil
function ns.RecipesForProduct(id) Index(); return byProduct[id] end
-- every recipe spell of a profession (shared list, read only)
function ns.RecipesForSkill(skill) Index(); return bySkill[skill] or EMPTY end

function ns.RecipeName(spell)
  local r = ns.Recipe(spell)
  local n = r and r[5] ~= "" and r[5] or (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell))
  return n or ("Recipe " .. spell)
end

function ns.RecipeIcon(spell)
  local r = ns.Recipe(spell)
  if r and r[3] > 0 then return ns.ItemIcon(r[3]) end
  return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell) or 134400
end

local function SpellKnown(spell)
  return C_SpellBook.IsSpellKnown(spell) or false
end

-- Quick pass at login: adds recipes the spellbook reports as known (never removes;
-- the profession window read below is the exact one).
function ns.ScanRecipesFromSpellbook()
  if ns.demo then return end
  local me = ns.me
  if not me or not me.profs or not ns.RECIPE_DATA then return end
  me.recipes = me.recipes or {}
  for skill in pairs(me.profs) do
    for _, spell in ipairs(ns.RecipesForSkill(skill)) do
      if not me.recipes[spell] then
        local ok, known = pcall(SpellKnown, spell)
        if ok and known then me.recipes[spell] = true end
      end
    end
  end
  -- forget recipes of professions this character dropped
  for spell in pairs(me.recipes) do
    local r = ns.Recipe(spell)
    if r and not me.profs[r[1]] then me.recipes[spell] = nil end
  end
end

-- Exact read while a profession window is open
function ns.ScanRecipesFromWindow()
  if ns.demo then return end
  local me = ns.me
  local api = C_TradeSkillUI
  if not me or not api or not api.GetAllRecipeIDs or not api.GetRecipeInfo then return end
  local ok, ids = pcall(api.GetAllRecipeIDs)
  if not ok or type(ids) ~= "table" or #ids == 0 then return end
  me.recipes = me.recipes or {}
  me.recipesScanned = me.recipesScanned or {}
  local learned, skills = {}, {}
  for _, id in ipairs(ids) do
    local okInfo, info = pcall(api.GetRecipeInfo, id)
    local r = ns.Recipe(id)
    if r then skills[r[1]] = true end
    if okInfo and type(info) == "table" and info.learned then learned[id] = true end
  end
  local changed = false
  for skill in pairs(skills) do
    for _, spell in ipairs(ns.RecipesForSkill(skill)) do
      local v = learned[spell] or nil
      if me.recipes[spell] ~= v then me.recipes[spell] = v; changed = true end
    end
    me.recipesScanned[skill] = time()
  end
  for id in pairs(learned) do
    if not me.recipes[id] then me.recipes[id] = true; changed = true end
  end
  -- the window fires list updates constantly while open; only announce real changes
  if changed then ns.Changed() end
end

-- Number of known recipes per profession for a character: { [skill] = n }
function ns.KnownRecipeCounts(c)
  local out = {}
  for spell in pairs(c.recipes or {}) do
    local r = ns.Recipe(spell)
    if r then out[r[1]] = (out[r[1]] or 0) + 1 end
  end
  return out
end

-- Who knows / can learn a recipe, among shown characters of your faction.
-- Returns { known = {keys}, canLearn = {keys}, tooLow = {{key, rank}}, skill, min }
function ns.RecipeStatus(spell)
  return ns.Memo(spell, function() return ns.BuildRecipeStatus(spell) or false end) or nil
end

function ns.BuildRecipeStatus(spell)
  local r = ns.Recipe(spell)
  if not r then return nil end
  local st = { known = {}, canLearn = {}, tooLow = {}, skill = r[1], min = r[2] }
  for _, key in ipairs(ns.SortedChars(true)) do
    local c = ns.db.chars[key]
    local rank = c.profs and c.profs[r[1]]
    if c.recipes and c.recipes[spell] then
      st.known[#st.known + 1] = key
    elseif rank then
      if rank >= r[2] then st.canLearn[#st.canLearn + 1] = key else st.tooLow[#st.tooLow + 1] = { key = key, rank = rank } end
    end
  end
  return st
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("SKILL_LINES_CHANGED")
ev:RegisterEvent("TRADE_SKILL_SHOW")
ev:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
ev:RegisterEvent("NEW_RECIPE_LEARNED")
local pendingWindowScan
ev:SetScript("OnEvent", function(_, event, arg1)
  if not ns.me or ns.demo then return end
  if event == "NEW_RECIPE_LEARNED" and type(arg1) == "number" and ns.RECIPE_DATA[arg1] then
    ns.me.recipes = ns.me.recipes or {}
    ns.me.recipes[arg1] = true
    ns.Changed()
  end
  if event == "SKILL_LINES_CHANGED" then
    ns.ScanProfessions()
    ns.Changed()
  elseif not pendingWindowScan then
    -- the list fills over a few frames; read it once it settles
    pendingWindowScan = true
    C_Timer.After(0.5, function() pendingWindowScan = nil; ns.ScanRecipesFromWindow() end)
  end
end)
ns.On("READY", function()
  LocalizeNames()
  C_Timer.After(2, function()
    ns.ScanProfessions()
    ns.ScanRecipesFromSpellbook()
    ns.Changed()
  end)
end)
