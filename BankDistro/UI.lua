-- BankDistro: main panel (Overview · Items · Recipes · Homes · Exclude · Plan · Mail · Sell · Bags · Characters)
local ADDON, ns = ...

---@class BankDistroColumnButton : Button
---@field key string|nil character key shown in this column
---@field text FontString

local UI = {}
ns.UI = UI

local ROW_H = 22
local NAME_W, TOTAL_W, VALUE_W, COL_W, MAX_COLS = 236, 64, 80, 66, 8
local COLS_X = NAME_W + TOTAL_W + VALUE_W
local LIST_W = COLS_X + COL_W * MAX_COLS
local FRAME_W, FRAME_H = LIST_W + 44, 560
local TABS = { "Overview", "Items", "Recipes", "Homes", "Exclude", "Plan", "Mail", "Sell", "Bags", "Characters" }
local TAB_INDEX = { overview = 1, items = 2, recipes = 3, homes = 4, exclude = 5, plan = 6, mail = 7, sell = 8, bags = 9, chars = 10 }

local f
local panels = {}
local state = { search = "", category = "ALL", misplaced = false, colOffset = 0 }
UI.state = state

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local FACTION_ICON = {
  Alliance = "|TInterface\\FriendsFrame\\PlusManz-Alliance:14:14|t",
  Horde = "|TInterface\\FriendsFrame\\PlusManz-Horde:14:14|t",
}
local NONE_TEXT = "|cff808080— none —|r"

local function ClassWrap(c, text)
  local color = c and c.class and C_ClassColor and C_ClassColor.GetClassColor(c.class)
  return color and color:WrapTextInColorCode(text) or text
end

-- Short label for column headers (realm marked with * when not yours)
local function ShortName(key)
  local c = ns.db.chars[key]
  if not c then return "?" end
  if c.isGuild then return "|cff40ff40Guild\n" .. c.name .. "|r" end
  local n = c.name
  if c.realm ~= ns.me.realm then n = n .. "*" end
  -- "First Surname" (Forever) -> two lines so shared first names stay readable
  local sep = Constants and Constants.CharacterNameSeparatorConsts and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR or " "
  if ns.UsesSurnames() then
    local i = n:find(sep, 1, true)
    if i then n = n:sub(1, i - 1) .. "\n" .. n:sub(i + #sep) end
  end
  return ClassWrap(c, n)
end

local function FullName(key, withFaction)
  local c = ns.db.chars[key]
  if not c then return NONE_TEXT end
  local n = ns.TooltipCharName(key)
  if withFaction and c.faction and FACTION_ICON[c.faction] then n = FACTION_ICON[c.faction] .. " " .. n end
  return n
end
UI.FullName = FullName

local function QualityText(name, q)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c and c.hex then return c.hex .. name .. "|r" end
  return name
end
UI.QualityText = QualityText

local function Age(t)
  if not t then return "|cffff6060never|r" end
  local d = time() - t
  if d < 120 then return "|cff40ff40now|r" end
  if d < 3600 then return math.floor(d / 60) .. "m ago" end
  if d < 86400 then return math.floor(d / 3600) .. "h ago" end
  local days = math.floor(d / 86400)
  local s = days .. "d ago"
  if days >= 7 then s = "|cffffa040" .. s .. "|r" end
  return s
end

local function Money(m)
  m = m or 0
  return GetMoneyString(m, true)
end

local function Text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function SetupRowBase(row)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  row:GetHighlightTexture():SetAlpha(0.5)
  row.stripe = row:CreateTexture(nil, "BACKGROUND")
  row.stripe:SetAllPoints()
  row.stripe:SetColorTexture(1, 1, 1, 0.035)
end

local function CreateList(parent, initializer)
  local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_H)
  view:SetElementInitializer("Button", initializer)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  return box
end

local function SetListData(box, list)
  box:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants.RetainScrollPosition)
end

local function CreateCheck(parent, label, tip, onClick)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb.label = Text(cb, "GameFontHighlightSmall")
  cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
  cb.label:SetText(label)
  cb:SetHitRectInsets(0, -cb.label:GetStringWidth() - 4, 0, 0)
  cb:SetScript("OnClick", function(self)
    PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    onClick(self:GetChecked())
  end)
  if tip then
    cb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(label)
      GameTooltip:AddLine(tip, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", GameTooltip_Hide)
  end
  return cb
end

local function HeaderLabel(parent, text, x, w, justify)
  local fs = Text(parent, "GameFontNormalSmall", justify)
  fs:SetPoint("LEFT", parent, "LEFT", x, 0)
  if w then fs:SetWidth(w) end
  fs:SetText(text)
  return fs
end

-- Dropdown menu to pick a home character
function UI.OpenHomeMenu(owner, title, getCurrent, setHome)
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(title)
    root:CreateRadio(NONE_TEXT, function() return getCurrent() == nil end, function() setHome(nil) end)
    for _, key in ipairs(ns.SortedChars(false, false, true)) do
      root:CreateRadio(FullName(key, true), function() return getCurrent() == key end, function() setHome(key) end)
    end
  end)
end

local CLASS_ORDER = { [7] = 1, [9] = 2, [5] = 3, [0] = 4, [3] = 5, [4] = 6, [2] = 7, [15] = 8 }

function UI.DiscoverCategories()
  local cats = {}
  for id, it in pairs(ns.Aggregate()) do
    local key, _, classID, subID = ns.ItemCategory(id)
    if key then
      local c = cats[key]
      if not c then c = { key = key, classID = classID, subID = subID, items = 0, total = 0, value = 0 }; cats[key] = c end
      c.items = c.items + 1
      c.total = c.total + it.total
      c.value = c.value + ns.Value(id, it.total, it.bound)
    end
  end
  for key in pairs(ns.db.rules.cat) do
    if not cats[key] then
      local _, _, cid, sid = ns.CategoryName(key)
      cats[key] = { key = key, classID = cid or 99, subID = sid, items = 0, total = 0, value = 0 }
    end
  end
  local list = {}
  for _, c in pairs(cats) do
    c.label, c.parent = ns.CategoryName(c.key)
    list[#list + 1] = c
  end
  table.sort(list, function(a, b)
    local oa, ob = CLASS_ORDER[a.classID] or (50 + a.classID), CLASS_ORDER[b.classID] or (50 + b.classID)
    if oa ~= ob then return oa < ob end
    return a.label < b.label
  end)
  return list
end

-- Gold value per category, and of each item class ("All <class>"), cached until the data
-- changes: { byKey = { [key] = value }, top = the category worth the most }.
function UI.CategoryValues()
  return ns.Memo("categoryValues", function()
    local byKey, top = {}, nil
    for _, c in ipairs(UI.DiscoverCategories()) do
      byKey[c.key] = (byKey[c.key] or 0) + c.value
      if c.parent then
        local classKey = tostring(c.classID)
        byKey[classKey] = (byKey[classKey] or 0) + c.value
      end
      if c.value > 0 and (not top or c.value > top.value) then top = c end
    end
    return { byKey = byKey, top = top or false }
  end)
end

local function WithValue(label, value, isTop)
  if not value or value <= 0 then return label end
  return ("%s  |cff%s%s|r"):format(label, isTop and "ffd700" or "9d9d9d", ns.ShortMoney(value):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
---------------------------------------------------------------------------
-- Overview tab: item × character matrix
---------------------------------------------------------------------------
local function CellOnEnter(cell)
  local row = cell:GetParent()
  local key = UI.columns and UI.columns[cell.index]
  if not key or not row.data then return end
  local c = ns.db.chars[key]
  local cc = row.data.counts[key]
  GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
  GameTooltip:SetText(FullName(key, true))
  GameTooltip:AddLine(QualityText(row.data.name, row.data.quality))
  for _, b in ipairs(ns.BUCKETS) do
    local n = cc and cc[b] or 0
    GameTooltip:AddDoubleLine(ns.BUCKET_LABEL[b], n > 0 and BreakUpLargeNumbers(n) or "-", 1, 0.82, 0, 1, 1, 1)
  end
  if cc and cc.total > 0 then
    local v = ns.Value(row.data.id, cc.total)
    if v > 0 then GameTooltip:AddDoubleLine("Value", ns.ShortMoney(v), 1, 0.82, 0, 1, 1, 1) end
  end
  if row.data.home == key then
    GameTooltip:AddLine("This is the item's home.", 0.25, 1, 0.25)
  elseif row.data.home and cc and (cc.bags + cc.bank) > 0 and not c.ignoreSource then
    GameTooltip:AddLine("Should go to " .. FullName(row.data.home) .. ".", 1, 0.6, 0.2)
  end
  GameTooltip:AddLine(("Bank recorded %s"):format(Age(c.bankScanned)), 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

-- Right-click menu for an item: exception home + keep limit
function UI.ItemMenu(owner, id, name)
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(name)
    root:CreateCheckbox("Leave out of distribution", function() return (ns.IsExcluded(id)) end, function()
      ns.SetItemDistributed(id, (ns.IsExcluded(id)))
    end)
    local sub = root:CreateButton("Exception home")
    sub:CreateRadio(NONE_TEXT, function() return ns.db.rules.item[id] == nil end, function() ns.SetItemHome(id, nil) end, id)
    for _, key in ipairs(ns.SortedChars(false, false, true)) do
      sub:CreateRadio(FullName(key, true), function() return ns.db.rules.item[id] == key end, function() ns.SetItemHome(id, key) end)
    end
    local keep = root:CreateButton("Keep on a character")
    for _, key in ipairs(ns.SortedChars(false, false, true)) do
      local n = ns.HoldAmount(key, id)
      keep:CreateButton(FullName(key, true) .. (n > 0 and ("  |cffffd100" .. n .. "|r") or ""), function() UI.OpenHoldDialog(key, id) end)
    end
    local cap = ns.db.rules.cap[id]
    root:CreateButton(cap and ("Keep limit: " .. cap .. "...") or "Set keep limit...", function() UI.OpenCapDialog(id) end)
  end)
end

local function ItemRowOnClick(row, button)
  local id = row.data and row.data.id
  if not id then return end
  if button == "RightButton" then
    UI.ItemMenu(row, id, row.data.name)
    return
  end
  local link = ns.ItemLink(id)
  if link and (IsShiftKeyDown() or IsControlKeyDown()) then HandleModifiedItemClick(link) end
end

local function InitItemRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 4, 0)
    row.homeMark = row:CreateTexture(nil, "OVERLAY")
    row.homeMark:SetSize(10, 10)
    row.homeMark:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 3, -2)
    row.homeMark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.name = Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetWidth(NAME_W - 34)
    row.total = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.total:SetPoint("LEFT", row, "LEFT", NAME_W, 0)
    row.total:SetWidth(TOTAL_W - 8)
    row.value = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.value:SetPoint("LEFT", row, "LEFT", NAME_W + TOTAL_W, 0)
    row.value:SetWidth(VALUE_W - 8)
    row.cells = {}
    for i = 1, MAX_COLS do
      local cell = CreateFrame("Frame", nil, row)
      cell.index = i
      cell:SetSize(COL_W, ROW_H)
      cell:SetPoint("LEFT", row, "LEFT", COLS_X + (i - 1) * COL_W, 0)
      cell.bg = cell:CreateTexture(nil, "BACKGROUND", nil, 1)
      cell.bg:SetPoint("TOPLEFT", 2, -1)
      cell.bg:SetPoint("BOTTOMRIGHT", -2, 1)
      cell.text = Text(cell, "GameFontHighlightSmall", "CENTER")
      cell.text:SetAllPoints()
      cell:SetMouseMotionEnabled(true)
      if cell.SetMouseClickEnabled then cell:SetMouseClickEnabled(false) end
      cell:SetScript("OnEnter", CellOnEnter)
      cell:SetScript("OnLeave", GameTooltip_Hide)
      row.cells[i] = cell
    end
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.data.id)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine("Right-click: exception home, keep limit", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", ItemRowOnClick)
  end

  row.data = data
  row.stripe:SetShown(data.index % 2 == 0)
  row.icon:SetTexture(ns.ItemIcon(data.id))
  row.homeMark:SetShown(data.home ~= nil)
  row.name:SetText(QualityText(data.name, data.quality))
  row.total:SetText(BreakUpLargeNumbers(data.total))
  row.value:SetText(data.value > 0 and ns.ShortMoney(data.value) or "|cff505050-|r")
  for i, cell in ipairs(row.cells) do
    local key = UI.columns[i]
    local cc = key and data.counts[key]
    local n = cc and cc.total or 0
    cell.bg:Hide()
    if not key then
      cell.text:SetText("")
    elseif n == 0 then
      cell.text:SetText(key == data.home and "|cff40ff40·|r" or "|cff505050·|r")
      if key == data.home then cell.bg:SetColorTexture(0.25, 1, 0.25, 0.08); cell.bg:Show() end
    else
      local c = ns.db.chars[key]
      local txt = BreakUpLargeNumbers(n)
      if key == data.home then
        cell.text:SetText("|cff40ff40" .. txt .. "|r")
        cell.bg:SetColorTexture(0.25, 1, 0.25, 0.12); cell.bg:Show()
      elseif data.home and not c.ignoreSource and (cc.bags + cc.bank) > 0 then
        cell.text:SetText("|cffffa040" .. txt .. "|r")
        cell.bg:SetColorTexture(1, 0.6, 0.15, 0.12); cell.bg:Show()
      elseif cc.mail == n then
        cell.text:SetText("|cff9fc7ff" .. txt .. "|r") -- only in mailbox
      else
        cell.text:SetText(txt)
      end
    end
  end
end

local function BuildOverview(p)
  local search = CreateFrame("EditBox", nil, p, "SearchBoxTemplate")
  search:SetSize(190, 20)
  search:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -33)
  search:HookScript("OnTextChanged", function(self)
    state.search = self:GetText() or ""
    UI.Refresh()
  end)
  p.search = search

  local dd = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
  dd:SetWidth(170)
  dd:SetPoint("LEFT", search, "RIGHT", 10, 0)
  dd:SetDefaultText("All items")
  dd:SetupMenu(function(_, root)
    local function IsSel(v) return state.category == v end
    local function SetSel(v) state.category = v; UI.Refresh() end
    root:CreateRadio("All items", IsSel, SetSel, "ALL")
    root:CreateRadio("Has a home", IsSel, SetSel, "HOMED")
    root:CreateRadio("No home yet", IsSel, SetSel, "UNHOMED")
    local lastClass
    local values = UI.CategoryValues()
    local topKey = values.top and values.top.key
    for _, cat in ipairs(UI.DiscoverCategories()) do
      if cat.classID ~= lastClass then
        lastClass = cat.classID
        root:CreateDivider()
        if cat.parent then
          root:CreateRadio(WithValue("All " .. cat.parent, values.byKey[tostring(cat.classID)]), IsSel, SetSel, tostring(cat.classID))
        end
      end
      local label = cat.parent and ("   " .. cat.label) or cat.label
      root:CreateRadio(WithValue(label, values.byKey[cat.key], cat.key == topKey), IsSel, SetSel, cat.key)
    end
    local byProf = root:CreateButton("Used by profession")
    for _, pr in ipairs(ns.ReagentProfessions()) do
      byProf:CreateRadio(pr.name, IsSel, SetSel, "prof:" .. pr.skill)
    end
  end)
  p.dropdown = dd

  local mis = CreateCheck(p, "Misplaced only", "Show only items that have a home but sit (partly) on another character.", function(v)
    state.misplaced = v
    UI.Refresh()
  end)
  mis:SetPoint("LEFT", dd, "RIGHT", 12, 0)

  local fac = CreateCheck(p, "All factions", "Also show characters of the other faction. Mail cannot cross factions.", function(v)
    ns.db.ui.allFactions = v
    state.colOffset = 0
    UI.Refresh()
  end)
  fac:SetPoint("LEFT", mis.label, "RIGHT", 14, -1)
  p.facCheck = fac

  -- which characters the addon shows at all
  local who = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
  who:SetWidth(130)
  who:SetPoint("LEFT", fac.label, "RIGHT", 14, 1)
  who:SetDefaultText("Characters")
  who:SetupMenu(function(_, root)
    root:CreateTitle("Show these characters")
    for _, key in ipairs(ns.SortedChars(not ns.db.ui.allFactions, true)) do
      root:CreateCheckbox(FullName(key, true),
        function() return not ns.IsHidden(key) end,
        function() ns.SetHidden(key, not ns.IsHidden(key)) end)
    end
    root:CreateDivider()
    root:CreateButton("Show all", function() wipe(ns.db.ui.hiddenChars); ns.Changed() end)
  end)
  local function WhoText()
    local all, shown = 0, 0
    for _, key in ipairs(ns.SortedChars(not ns.db.ui.allFactions, true)) do
      all = all + 1
      if not ns.IsHidden(key) then shown = shown + 1 end
    end
    return shown == all and "All characters" or ("%d of %d chars"):format(shown, all)
  end
  if who.SetSelectionText then who:SetSelectionText(WhoText) end
  who.WhoText = WhoText
  p.who = who

  -- column pager
  local function Pager(dir)
    local b = CreateFrame("Button", nil, p)
    b:SetSize(24, 24)
    local base = dir < 0 and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-"
    b:SetNormalTexture(base .. "Up")
    b:SetPushedTexture(base .. "Down")
    b:SetDisabledTexture(base .. "Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", function()
      state.colOffset = math.max(0, state.colOffset + dir * MAX_COLS)
      UI.Refresh()
    end)
    return b
  end
  p.next = Pager(1)
  p.next:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -31)
  p.prev = Pager(-1)
  p.prev:SetPoint("RIGHT", p.next, "LEFT", -2, 0)
  p.pageText = Text(p, "GameFontNormalSmall", "RIGHT")
  p.pageText:SetPoint("RIGHT", p.prev, "LEFT", -4, 0)

  -- header
  local hdr = CreateFrame("Frame", nil, p)
  hdr:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -4)
  hdr:SetSize(LIST_W, 28)
  HeaderLabel(hdr, "Item", 28)
  HeaderLabel(hdr, "Total", NAME_W, TOTAL_W - 8, "RIGHT")
  HeaderLabel(hdr, "Value", NAME_W + TOTAL_W, VALUE_W - 8, "RIGHT")
  p.hdrCols = {}
  for i = 1, MAX_COLS do
    local b = CreateFrame("Button", nil, hdr) --[[@as BankDistroColumnButton]]
    b:SetSize(COL_W, 28)
    b:SetPoint("LEFT", hdr, "LEFT", COLS_X + (i - 1) * COL_W, 0)
    b.text = Text(b, "GameFontNormalSmall", "CENTER")
    b.text:SetWordWrap(true)
    b.text:SetMaxLines(2)
    b.text:SetPoint("LEFT", 2, 0)
    b.text:SetPoint("RIGHT", -2, 0)
    b:SetScript("OnEnter", function(self)
      if not self.key then return end
      local c = ns.db.chars[self.key]
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(FullName(self.key, true))
      if c.level then GameTooltip:AddLine(LEVEL .. " " .. c.level, 1, 1, 1) end
      if c.isGuild then GameTooltip:AddLine("Guild bank: open it once in a while to update", 0.25, 1, 0.25) end
      if not c.isGuild then GameTooltip:AddDoubleLine("Bags recorded", Age(c.bagsScanned), 1, 0.82, 0, 1, 1, 1) end
      GameTooltip:AddDoubleLine("Bank recorded", Age(c.bankScanned), 1, 0.82, 0, 1, 1, 1)
      if not c.isGuild then GameTooltip:AddDoubleLine("Mail recorded", Age(c.mailScanned), 1, 0.82, 0, 1, 1, 1) end
      GameTooltip:AddDoubleLine("Items worth", ns.ShortMoney(ns.CharValue(self.key)), 1, 0.82, 0, 1, 1, 1)
      if ns.IsStale(c) then GameTooltip:AddLine("Bank not opened for 7+ days: counts may be out of date.", 1, 0.6, 0.2, true) end
      if c.ignoreSource and not c.isGuild then GameTooltip:AddLine("Keeps what it carries (not a source)", 0.6, 0.6, 0.6) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    p.hdrCols[i] = b
  end
  local line = hdr:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 1, 1, 0.12)
  line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT", 0, -1)
  line:SetPoint("BOTTOMRIGHT", 0, -1)

  p.list = CreateList(p, InitItemRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -35)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)

  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
end

local function RefreshOverview(p)
  p.facCheck:SetChecked(ns.db.ui.allFactions)
  if not (p.who.IsMenuOpen and p.who:IsMenuOpen()) then
    p.who:GenerateMenu()
    if not p.who.SetSelectionText and p.who.OverrideText then p.who:OverrideText(p.who.WhoText()) end
  end
  local chars = ns.SortedChars(not ns.db.ui.allFactions)
  local filter = {}
  for _, k in ipairs(chars) do filter[k] = true end

  local maxOff = math.max(0, #chars - MAX_COLS)
  if state.colOffset > maxOff then state.colOffset = maxOff end
  local cols = {}
  for i = 1, MAX_COLS do cols[i] = chars[i + state.colOffset] end
  UI.columns = cols
  for i, b in ipairs(p.hdrCols) do
    b.key = cols[i]
    b.text:SetText(cols[i] and (ShortName(cols[i]) .. (ns.IsStale(ns.db.chars[cols[i]]) and " |cffffa040!|r" or "")) or "")
    b:SetShown(cols[i] ~= nil)
  end
  local paging = #chars > MAX_COLS
  p.prev:SetShown(paging); p.next:SetShown(paging); p.pageText:SetShown(paging)
  p.prev:SetEnabled(state.colOffset > 0)
  p.next:SetEnabled(state.colOffset < maxOff)
  p.pageText:SetText(("%d-%d of %d"):format(state.colOffset + 1, math.min(#chars, state.colOffset + MAX_COLS), #chars))

  local q = state.search:lower()
  local rows = {}
  for id, it in pairs(ns.Aggregate(filter)) do
    local name, quality = ns.ItemName(id)
    local ok = q == "" or name:lower():find(q, 1, true) ~= nil
    if ok and state.category ~= "ALL" then
      if state.category == "HOMED" then ok = ns.GetHome(id) ~= nil
      elseif state.category == "UNHOMED" then ok = ns.GetHome(id) == nil
      elseif state.category:sub(1, 5) == "prof:" then
        local skill, uses = tonumber(state.category:sub(6)), ns.ItemUses(id)
        ok = false
        for _, u in ipairs(uses or {}) do if u.skill == skill then ok = true end end
      else
        local key, classKey = ns.ItemCategory(id)
        ok = key == state.category or classKey == state.category
      end
    end
    if ok and state.misplaced then ok = ns.IsMisplaced(it) end
    if ok then
      it.name, it.quality, it.home = name, quality, ns.GetHome(id)
      it.value = ns.Value(id, it.total, it.bound)
      rows[#rows + 1] = it
    end
  end
  local worth = 0
  for _, r in ipairs(rows) do worth = worth + r.value end
  table.sort(rows, function(a, b)
    if a.name == b.name then return a.id < b.id end
    return a.name < b.name
  end)
  for i, r in ipairs(rows) do r.index = i end
  SetListData(p.list, rows)

  p.empty:SetShown(#rows == 0)
  p.empty:SetText(state.misplaced and "Nothing is misplaced. Every item with a home is already there." or "No items match.")
  local top = UI.CategoryValues().top
  local topText = top and ("  ·  most value: |cffffd700%s|r %s"):format(top.parent and (top.parent .. ": " .. top.label) or top.label, ns.ShortMoney(top.value)) or ""
  f.status:SetText(("%d items · %s%s  ·  |cff40ff40green|r = home   |cffffa040orange|r = should move   |cff9fc7ffblue|r = in mailbox   |cffffa040!|r = bank not checked lately%s"):format(
    #rows, ns.ShortMoney(worth), topText, ns.HasPrices() and "" or "   (install Auctionator for AH values)"))
end

---------------------------------------------------------------------------
-- Homes tab: one banker per profession / category
---------------------------------------------------------------------------
local function InitHomeRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 10, 0)
    row.label = Text(row, "GameFontHighlight")
    row.hint = Text(row, "GameFontDisableSmall")
    row.hint:SetPoint("LEFT", row, "LEFT", 250, 0)
    row.hint:SetWidth(250)
    row.count = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.count:SetPoint("LEFT", row, "LEFT", 500, 0)
    row.count:SetWidth(130)
    row.btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.btn:SetSize(180, 20)
    row.btn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.btn:SetScript("OnClick", function(self)
      local d = self:GetParent().data
      if d.kind == "cat" then
        UI.OpenHomeMenu(self, "Store " .. d.label .. " on...",
          function() return ns.db.rules.cat[d.key] end,
          function(key) ns.SetCategoryHome(d.key, key) end)
      else
        UI.OpenHomeMenu(self, "Store " .. d.label .. " on...",
          function() return ns.db.rules.item[d.id] end,
          function(key) ns.SetItemHome(d.id, key) end)
      end
    end)
    row:SetScript("OnEnter", function(self)
      local d = self.data
      if d.kind == "item" then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(d.id)
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end

  row.data = data
  row.label:ClearAllPoints()
  if data.kind == "header" then
    row.stripe:Hide()
    row.icon:Hide()
    row.label:SetFontObject("GameFontNormal")
    row.label:SetPoint("LEFT", row, "LEFT", 6, -2)
    row.label:SetText(data.label)
    row.hint:SetText("")
    row.count:SetText("")
    row.btn:Hide()
    return
  end
  row.stripe:SetShown(data.index % 2 == 0)
  row.label:SetFontObject("GameFontHighlight")
  row.btn:Show()
  if data.kind == "item" then
    row.icon:Show()
    row.icon:SetTexture(ns.ItemIcon(data.id))
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetText(QualityText(data.label, data.quality))
    row.label:SetWidth(210)
    row.hint:SetText("item exception")
    row.count:SetText(data.total > 0 and BreakUpLargeNumbers(data.total) .. " owned" or "")
    row.btn:SetText(FullName(ns.db.rules.item[data.id]))
  else
    row.icon:Hide()
    row.label:SetPoint("LEFT", row, "LEFT", 16, 0)
    row.label:SetWidth(230)
    row.label:SetText(data.label)
    local sug = not ns.db.rules.cat[data.key] and UI.homeSuggestions and UI.homeSuggestions[data.key]
    if sug then
      row.hint:SetText("|cff40ff40Suggested:|r " .. FullName(sug.char) .. " |cff9d9d9d(" .. sug.prof .. ")|r")
    elseif ns.IsCategoryExcluded(data.key) then
      row.hint:SetText("|cff9d9d9dNot distributed (Exclude tab)|r")
    else
      row.hint:SetText(ns.PROFESSION_HINT[data.key] or "")
    end
    row.count:SetText(data.items > 0 and ("%d types · %s"):format(data.items, BreakUpLargeNumbers(data.total)) or "|cff606060none owned|r")
    row.btn:SetText(FullName(ns.db.rules.cat[data.key]))
  end
end


---------------------------------------------------------------------------
-- Rules & holds (second view of the Homes tab)
---------------------------------------------------------------------------
local homesState = { view = "cats" } -- "cats" or "rules"

local QUALITY_CHOICES = { 0, 1, 2, 3, 4, 5 }

local ruleEditor
function UI.OpenRuleEditor(index)
  local editing = index and ns.db.rules.list[index]
  local r = editing and CopyTable(editing) or {}
  if not ruleEditor then
    local d = CreateFrame("Frame", "BankDistroRuleEditor", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(d)
    d:SetSize(420, 290)
    d:SetPoint("CENTER", 0, 100)
    d:SetFrameStrata("DIALOG")
    d:EnableMouse(true)
    tinsert(UISpecialFrames, "BankDistroRuleEditor")
    local y = -10
    local function Row(label)
      local fs = Text(d, "GameFontNormal")
      fs:SetPoint("TOPLEFT", d.Inset, "TOPLEFT", 12, y - 4)
      fs:SetWidth(110)
      fs:SetText(label)
      y = y - 34
      return fs
    end
    local function Dropdown(label, build)
      local fs = Row(label)
      local dd = CreateFrame("DropdownButton", nil, d, "WowStyle1DropdownTemplate")
      dd:SetWidth(240)
      dd:SetPoint("LEFT", fs, "RIGHT", 8, 0)
      dd:SetDefaultText("Choose...")
      dd:SetupMenu(build)
      return dd
    end
    d.to = Dropdown("Send to", function(_, root)
      for _, key in ipairs(ns.SortedChars(false, false, true)) do
        root:CreateRadio(FullName(key, true), function(k) return d.rule.to == k end, function(k) d.rule.to = k end, key)
      end
    end)
    d.cat = Dropdown("Category", function(_, root)
      local function IsSel(k) return d.rule.cat == k end
      local function SetSel(k) d.rule.cat = k end
      root:CreateRadio("Any item", function() return d.rule.cat == nil end, function() d.rule.cat = nil end)
      local lastClass
      for _, cat in ipairs(UI.DiscoverCategories()) do
        if cat.classID ~= lastClass then
          lastClass = cat.classID
          root:CreateDivider()
          if cat.parent then root:CreateRadio("All " .. cat.parent, IsSel, SetSel, tostring(cat.classID)) end
        end
        root:CreateRadio(cat.parent and ("   " .. cat.label) or cat.label, IsSel, SetSel, cat.key)
      end
    end)
    d.bind = Dropdown("Binding", function(_, root)
      root:CreateRadio("Any", function() return d.rule.bind == nil end, function() d.rule.bind = nil end)
      root:CreateRadio("Binds when equipped", function() return d.rule.bind == "boe" end, function() d.rule.bind = "boe" end)
      root:CreateRadio("Doesn't bind", function() return d.rule.bind == "none" end, function() d.rule.bind = "none" end)
    end)
    d.quality = Dropdown("Quality", function(_, root)
      root:CreateRadio("Any", function() return d.rule.minQ == nil end, function() d.rule.minQ = nil end)
      for _, q in ipairs(QUALITY_CHOICES) do
        root:CreateRadio(ns.QualityName(q) .. " or better", function(v) return d.rule.minQ == v end, function(v) d.rule.minQ = v end, q)
      end
    end)
    local ilvl = Row("Item level")
    local function NumBox(anchor, x)
      local e = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
      e:SetSize(50, 20)
      e:SetPoint("LEFT", anchor, "RIGHT", x, 0)
      e:SetNumeric(true)
      e:SetAutoFocus(false)
      e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
      e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
      return e
    end
    d.minIlvl = NumBox(ilvl, 14)
    local dash = Text(d, "GameFontHighlight")
    dash:SetPoint("LEFT", d.minIlvl, "RIGHT", 6, 0)
    dash:SetText("to")
    d.maxIlvl = NumBox(dash, 10)
    local hint = Text(d, "GameFontDisableSmall")
    hint:SetPoint("LEFT", d.maxIlvl, "RIGHT", 8, 0)
    hint:SetText("(empty: any)")
    d.note = Text(d, "GameFontDisableSmall")
    d.note:SetPoint("TOPLEFT", d.Inset, "TOPLEFT", 12, y - 4)
    d.note:SetPoint("RIGHT", d.Inset, "RIGHT", -12, 0)
    d.note:SetWordWrap(true)
    d.note:SetText("Rules are checked top to bottom; the first match decides. Item exceptions come first, category homes last.")

    d.save = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    d.save:SetSize(90, 22)
    d.save:SetPoint("BOTTOMRIGHT", -6, 4)
    d.save:SetText(SAVE or "Save")
    d.save:SetScript("OnClick", function()
      local rule = d.rule
      if not rule.to then ns.Print("Choose who the items go to.") return end
      rule.minIlvl = tonumber(d.minIlvl:GetText())
      rule.maxIlvl = tonumber(d.maxIlvl:GetText())
      ns.SaveRule(rule, d.index)
      d:Hide()
    end)
    local cancel = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    cancel:SetSize(90, 22)
    cancel:SetPoint("RIGHT", d.save, "LEFT", -4, 0)
    cancel:SetText(CANCEL)
    cancel:SetScript("OnClick", function() d:Hide() end)
    ruleEditor = d
  end
  local d = ruleEditor
  d.rule, d.index = r, editing and index or nil
  if d.SetTitle then d:SetTitle(editing and ("Rule " .. index) or "New rule") end
  for _, dd in ipairs({ d.to, d.cat, d.bind, d.quality }) do
    if dd.GenerateMenu then dd:GenerateMenu() end
  end
  d.minIlvl:SetText(r.minIlvl and tostring(r.minIlvl) or "")
  d.maxIlvl:SetText(r.maxIlvl and tostring(r.maxIlvl) or "")
  d:Show()
end

local function RuleButton(row, w, text, onClick)
  local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  b:SetSize(w, 18)
  b:SetText(text)
  b:SetScript("OnClick", function(self) onClick(self:GetParent().data) end)
  return b
end

local function InitRuleRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(22, 22)
    row.check:SetPoint("LEFT", 4, 0)
    row.check:SetScript("OnClick", function(self) ns.ToggleRule(self:GetParent().data.index) end)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 32, 0)
    row.label = Text(row, "GameFontHighlightSmall")
    row.to = Text(row, "GameFontHighlightSmall")
    row.to:SetPoint("LEFT", row, "LEFT", 520, 0)
    row.to:SetWidth(170)
    row.del = RuleButton(row, 56, DELETE or "Delete", function(d)
      if d.kind == "rule" then ns.DeleteRule(d.index) else ns.SetHold(d.key, d.id, nil) end
    end)
    row.del:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.edit = RuleButton(row, 44, EDIT or "Edit", function(d)
      if d.kind == "rule" then UI.OpenRuleEditor(d.index) else UI.OpenHoldDialog(d.key, d.id) end
    end)
    row.edit:SetPoint("RIGHT", row.del, "LEFT", -2, 0)
    row.down = RuleButton(row, 44, "Down", function(d) ns.MoveRule(d.index, 1) end)
    row.down:SetPoint("RIGHT", row.edit, "LEFT", -2, 0)
    row.up = RuleButton(row, 34, "Up", function(d) ns.MoveRule(d.index, -1) end)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
    row:SetScript("OnEnter", function(self)
      if self.data.kind ~= "hold" then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.data.id)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.data = data
  row.label:ClearAllPoints()
  local isRule, isHold = data.kind == "rule", data.kind == "hold"
  row.check:SetShown(isRule)
  row.icon:SetShown(isHold)
  row.del:SetShown(isRule or isHold)
  row.edit:SetShown(isRule or isHold)
  row.up:SetShown(isRule)
  row.down:SetShown(isRule)
  if data.kind == "header" then
    row.stripe:Hide()
    row.label:SetFontObject("GameFontNormal")
    row.label:SetPoint("LEFT", row, "LEFT", 6, -2)
    row.label:SetWidth(700)
    row.label:SetText(data.text)
    row.to:SetText("")
    return
  end
  row.stripe:SetShown(data.n % 2 == 0)
  row.label:SetFontObject("GameFontHighlightSmall")
  if isRule then
    local r = data.rule
    row.check:SetChecked(not r.off)
    row.label:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
    row.label:SetWidth(470)
    row.label:SetText(("|cff9d9d9d%d.|r %s%s"):format(data.index, ns.RuleConditions(r),
      data.count and data.count > 0 and ("  |cff9d9d9d(%d item types)|r"):format(data.count) or ""))
    row.label:SetAlpha(r.off and 0.45 or 1)
    row.to:SetText("|cffffd100»|r " .. FullName(r.to, true))
    row.up:SetEnabled(data.index > 1)
    row.down:SetEnabled(data.index < #ns.db.rules.list)
  else
    row.icon:SetTexture(ns.ItemIcon(data.id))
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetWidth(460)
    row.label:SetAlpha(1)
    local name, q = ns.ItemName(data.id)
    row.label:SetText(QualityText(name, q) .. "  |cff9d9d9dkeep|r " .. data.amount)
    row.to:SetText("|cff9d9d9don|r " .. FullName(data.key, true))
  end
end

local function RefreshRules(p)
  local rows, n = {}, 0
  local list = ns.db.rules.list
  local counts = ns.RuleCounts()
  rows[#rows + 1] = { kind = "header", text = "Rules  |cff9d9d9d(top to bottom, first match wins; item exceptions come first, category homes last)|r" }
  for i, r in ipairs(list) do
    n = n + 1
    rows[#rows + 1] = { kind = "rule", index = i, rule = r, count = counts[i], n = n }
  end
  local holds = {}
  for key, items in pairs(ns.db.rules.hold) do
    if ns.db.chars[key] then
      for id, amount in pairs(items) do holds[#holds + 1] = { kind = "hold", key = key, id = id, amount = amount } end
    end
  end
  table.sort(holds, function(a, b)
    if a.key ~= b.key then return a.key < b.key end
    return (ns.ItemName(a.id)) < (ns.ItemName(b.id))
  end)
  rows[#rows + 1] = { kind = "header", text = "Kept on a character  |cff9d9d9d(right-click an item » Keep on a character)|r" }
  for _, h in ipairs(holds) do
    n = n + 1
    h.n = n
    rows[#rows + 1] = h
  end
  SetListData(p.rules, rows)
  f.status:SetText(("%d rule(s), %d item(s) kept on characters. Held amounts stay; only the rest is mailed or taken out."):format(#list, #holds))
end

function UI.ShowRules()
  homesState.view = "rules"
  UI.Refresh()
end

local function BuildHomes(p)
  local intro = Text(p, "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -34)
  intro:SetPoint("RIGHT", f, "RIGHT", -440, 0)
  intro:SetWordWrap(true)
  intro:SetText("Give each banker one or two professions: choose who keeps each kind of item. Items without a home stay where they are. " ..
    "Right-click an item for a per-item exception.")
  p.intro = intro

  p.suggest = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.suggest:SetSize(210, 22)
  p.suggest:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -32)
  p.suggest:SetScript("OnClick", function()
    local n = 0
    for cat, sug in pairs(UI.homeSuggestions or {}) do
      ns.db.rules.cat[cat] = sug.char
      n = n + 1
    end
    ns.Print(("Applied %d suggested home(s). Change any of them with the buttons on the right."):format(n))
    ns.Changed()
  end)
  p.suggest:SetScript("OnEnter", function(self)
    local known, total = ns.KnownProfessionCount()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Suggest homes from professions")
    GameTooltip:AddLine("Fills only categories without a home, picking the character whose professions use them (e.g. Tailoring » Cloth).", 1, 1, 1, true)
    GameTooltip:AddLine(("Professions known for %d of %d characters. Log in to the others once to include them."):format(known, total), 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  p.suggest:SetScript("OnLeave", GameTooltip_Hide)

  p.addRule = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.addRule:SetSize(210, 22)
  p.addRule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -32)
  p.addRule:SetText("Add rule...")
  p.addRule:SetScript("OnClick", function() UI.OpenRuleEditor(nil) end)

  local function ViewButton(text, view)
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(100, 22)
    b:SetText(text)
    b:SetScript("OnClick", function() homesState.view = view; UI.Refresh() end)
    return b
  end
  p.rulesBtn = ViewButton("Rules & holds", "rules")
  p.rulesBtn:SetPoint("RIGHT", p.suggest, "LEFT", -12, 0)
  p.catsBtn = ViewButton("Categories", "cats")
  p.catsBtn:SetPoint("RIGHT", p.rulesBtn, "LEFT", -4, 0)

  p.rules = CreateList(p, InitRuleRow)
  p.rules:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -6)
  p.rules:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)

  local hdr = CreateFrame("Frame", nil, p)
  hdr:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -4)
  hdr:SetSize(LIST_W, 20)
  HeaderLabel(hdr, "Category", 16)
  HeaderLabel(hdr, "Used by", 250)
  HeaderLabel(hdr, "You own", 500, 130, "RIGHT")
  HeaderLabel(hdr, "Home character", LIST_W - 186, 180, "CENTER")
  p.hdr = hdr

  p.list = CreateList(p, InitHomeRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -27)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)

  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
  p.empty:SetText("No items recorded yet. Log in to your characters (and open their banks) first.")
end

local function RefreshHomes(p)
  local rulesView = homesState.view == "rules"
  p.catsBtn:SetEnabled(rulesView)
  p.rulesBtn:SetEnabled(not rulesView)
  p.suggest:SetShown(not rulesView)
  p.addRule:SetShown(rulesView)
  p.hdr:SetShown(not rulesView)
  p.list:SetShown(not rulesView)
  p.rules:SetShown(rulesView)
  if rulesView then
    p.empty:Hide()
    RefreshRules(p)
    return
  end
  local rows = {}
  local lastClass
  local idx = 0
  local agg = ns.Aggregate()
  for _, cat in ipairs(UI.DiscoverCategories()) do
    if cat.classID ~= lastClass then
      lastClass = cat.classID
      rows[#rows + 1] = { kind = "header", label = cat.parent or cat.label }
    end
    idx = idx + 1
    cat.kind, cat.index = "cat", idx
    rows[#rows + 1] = cat
  end
  local items = {}
  for id in pairs(ns.db.rules.item) do
    local name, quality = ns.ItemName(id)
    items[#items + 1] = { kind = "item", id = id, label = name, quality = quality, total = agg[id] and agg[id].total or 0 }
  end
  if #items > 0 then
    table.sort(items, function(a, b) return a.label < b.label end)
    rows[#rows + 1] = { kind = "header", label = "Item exceptions" }
    for _, it in ipairs(items) do
      idx = idx + 1
      it.index = idx
      rows[#rows + 1] = it
    end
  end
  local keys = {}
  for _, r in ipairs(rows) do if r.kind == "cat" then keys[#keys + 1] = r.key end end
  UI.homeSuggestions = ns.SuggestHomes(keys)
  local nSug = 0
  for _ in pairs(UI.homeSuggestions) do nSug = nSug + 1 end
  p.suggest:SetText(nSug > 0 and ("Apply %d suggestion(s)"):format(nSug) or "No suggestions")
  p.suggest:SetEnabled(nSug > 0)

  SetListData(p.list, rows)
  p.empty:SetShown(#rows == 0)

  local homed, total = 0, 0
  for _, r in ipairs(rows) do
    if r.kind == "cat" then
      total = total + 1
      if ns.db.rules.cat[r.key] then homed = homed + 1 end
    end
  end
  f.status:SetText(("%d of %d categories have a home  ·  %d item exceptions"):format(homed, total, #items))
end

---------------------------------------------------------------------------
-- Exclude tab: categories and items that are never distributed
---------------------------------------------------------------------------
local exState = { search = "", onlyExcluded = false }

local function ExcludeCheckClicked(cb)
  local d = cb:GetParent().data
  local on = cb:GetChecked() and true or false
  if d.kind == "cat" then
    ns.SetCategoryExcluded(d.key, on)
  else
    ns.SetItemDistributed(d.id, not on)
  end
end

local function InitExcludeRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(22, 22)
    row.check:SetPoint("LEFT", 4, 0)
    row.check:SetScript("OnClick", ExcludeCheckClicked)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 32, 0)
    row.label = Text(row, "GameFontHighlight")
    row.hint = Text(row, "GameFontDisableSmall")
    row.hint:SetPoint("LEFT", row, "LEFT", 300, 0)
    row.hint:SetWidth(330)
    row.count = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.count:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.count:SetWidth(200)
    row:SetScript("OnEnter", function(self)
      if self.data.kind ~= "item" then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.data.id)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnMouseUp", function(self, button)
      if button == "RightButton" and self.data.kind == "item" then UI.ItemMenu(self, self.data.id, self.data.label) end
    end)
  end
  row.data = data
  row.label:ClearAllPoints()
  if data.kind == "header" then
    row.stripe:Hide()
    row.check:Hide()
    row.icon:Hide()
    row.label:SetFontObject("GameFontNormal")
    row.label:SetPoint("LEFT", row, "LEFT", 6, -2)
    row.label:SetWidth(600)
    row.label:SetText(data.label)
    row.hint:SetText("")
    row.count:SetText("")
    return
  end
  row.stripe:SetShown(data.index % 2 == 0)
  row.check:Show()
  row.label:SetFontObject("GameFontHighlightSmall")
  if data.kind == "cat" then
    row.icon:Hide()
    row.label:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
    row.label:SetWidth(260)
    row.label:SetText(data.isClass and ("|cffffd100" .. data.label .. "|r") or data.parent and ("   " .. data.parent .. " » " .. data.label) or data.label)
    local own = ns.db.rules.skipCat[data.key]
    local off = ns.IsCategoryExcluded(data.key)
    row.check:SetChecked(off)
    row.check:SetEnabled(own or not off) -- left out through its parent class: change it there
    row.hint:SetText(off and not own and "left out with its whole class" or (ns.PROFESSION_HINT[data.key] or ""))
    row.count:SetText(data.items > 0 and ("%d types · %s"):format(data.items, BreakUpLargeNumbers(data.total)) or "")
  else
    row.icon:Show()
    row.icon:SetTexture(ns.ItemIcon(data.id))
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetWidth(240)
    row.label:SetText(QualityText(data.label, data.quality))
    local off, src = ns.IsExcluded(data.id)
    row.check:SetChecked(off)
    row.check:SetEnabled(true)
    local catName = data.cat and ns.CategoryName(data.cat) or ""
    local own = ns.db.rules.skipItem[data.id]
    if own == true then
      row.hint:SetText("|cffffd100left out (this item)|r  " .. catName)
    elseif own == false then
      row.hint:SetText("|cff40ff40distributed anyway|r  " .. catName .. " is left out")
    elseif src == "cat" then
      row.hint:SetText("left out with " .. catName)
    else
      row.hint:SetText(catName)
    end
    row.count:SetText(BreakUpLargeNumbers(data.total) .. " owned")
  end
end

local function BuildExclude(p)
  local intro = Text(p, "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -32)
  intro:SetPoint("RIGHT", f, "RIGHT", -440, 0)
  intro:SetWordWrap(true)
  intro:SetText("Ticked items stay wherever they are: no plan, mail, deposit, misplaced flag or surplus. They are still counted everywhere.")

  local search = CreateFrame("EditBox", nil, p, "SearchBoxTemplate")
  search:SetSize(180, 20)
  search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -250, -34)
  search:HookScript("OnTextChanged", function(self)
    exState.search = (self:GetText() or ""):lower()
    UI.Refresh()
  end)
  local only = CreateCheck(p, "Only left out", "Show only categories and items that are left out (or distributed anyway).", function(v)
    exState.onlyExcluded = v
    UI.Refresh()
  end)
  only:SetPoint("LEFT", search, "RIGHT", 12, 0)
  p.reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.reset:SetSize(80, 22)
  p.reset:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -32)
  p.reset:SetText("Clear all")
  p.reset:SetScript("OnClick", function() StaticPopup_Show("BANKDISTRO_CLEAR_EXCLUDES") end)

  p.list = CreateList(p, InitExcludeRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -6)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)
  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
end

StaticPopupDialogs["BANKDISTRO_CLEAR_EXCLUDES"] = {
  text = "Distribute everything again?\n\nEvery left-out category and item is cleared.",
  button1 = YES,
  button2 = NO,
  OnAccept = function()
    wipe(ns.db.rules.skipCat)
    wipe(ns.db.rules.skipItem)
    ns.Changed()
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

local function RefreshExclude(p)
  local rows, idx = {}, 0
  local q, only = exState.search, exState.onlyExcluded
  local nCat, nItem = 0, 0
  for _ in pairs(ns.db.rules.skipCat) do nCat = nCat + 1 end
  for _ in pairs(ns.db.rules.skipItem) do nItem = nItem + 1 end

  -- split classes (Trade Goods, Consumables...) get an "All <class>" row above their subcategories
  local all, classRows = {}, {}
  for _, cat in ipairs(UI.DiscoverCategories()) do
    if cat.parent then
      local ck = tostring(cat.classID)
      local cr = classRows[ck]
      if not cr then
        cr = { key = ck, classID = cat.classID, label = "All " .. cat.parent, items = 0, total = 0, isClass = true }
        classRows[ck] = cr
        all[#all + 1] = cr
      end
      cr.items, cr.total = cr.items + cat.items, cr.total + cat.total
    end
    all[#all + 1] = cat
  end
  local cats = {}
  for _, cat in ipairs(all) do
    local show = (not only or ns.IsCategoryExcluded(cat.key))
      and (q == "" or cat.label:lower():find(q, 1, true) or (cat.parent and cat.parent:lower():find(q, 1, true)))
    if show then cats[#cats + 1] = cat end
  end
  if #cats > 0 then
    rows[#rows + 1] = { kind = "header", label = "Categories" }
    for _, cat in ipairs(cats) do
      idx = idx + 1
      cat.kind, cat.index = "cat", idx
      rows[#rows + 1] = cat
    end
  end

  local items = {}
  for id, it in pairs(ns.Aggregate()) do
    local name, quality = ns.ItemName(id)
    local show = (not only or ns.IsExcluded(id) or ns.db.rules.skipItem[id] == false)
      and (q == "" or name:lower():find(q, 1, true))
    if show then
      items[#items + 1] = { kind = "item", id = id, label = name, quality = quality, total = it.total, cat = (ns.ItemCategory(id)) }
    end
  end
  table.sort(items, function(a, b) return a.label < b.label end)
  if #items > 0 then
    rows[#rows + 1] = { kind = "header", label = "Items" .. (q == "" and not only and "  |cff9d9d9d(right-click for more)|r" or "") }
    for _, it in ipairs(items) do
      idx = idx + 1
      it.index = idx
      rows[#rows + 1] = it
    end
  end

  SetListData(p.list, rows)
  p.empty:SetShown(#rows == 0)
  p.empty:SetText(only and "Nothing is left out: everything with a home is distributed." or "Nothing matches.")
  p.reset:SetEnabled(nCat + nItem > 0)
  f.status:SetText(("%d categor%s and %d item rule(s) left out of distribution. Tick a category to leave all its items in place; tick or untick an item to override its category.")
    :format(nCat, nCat == 1 and "y" or "ies", nItem))
end

---------------------------------------------------------------------------
-- Plan tab: what has to move where
---------------------------------------------------------------------------
local function InitPlanRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 26, 0)
    row.label = Text(row, "GameFontHighlight")
    row.count = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.count:SetPoint("LEFT", row, "LEFT", 330, 0)
    row.count:SetWidth(80)
    row.where = Text(row, "GameFontDisableSmall")
    row.where:SetPoint("LEFT", row, "LEFT", 430, 0)
    row.where:SetWidth(180)
    row.note = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.note:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.note:SetWidth(360)
    row:SetScript("OnEnter", function(self)
      if self.data.kind == "move" then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.data.e.id)
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.data = data
  row.label:ClearAllPoints()
  if data.kind == "group" then
    local g = data.g
    row.stripe:Hide()
    row.icon:Hide()
    row.label:SetFontObject("GameFontNormal")
    row.label:SetPoint("LEFT", row, "LEFT", 6, -2)
    row.label:SetWidth(420)
    local extra = ""
    if g.sell then extra = extra .. "  |cff9d9d9d(surplus to sell)|r" end
    if g.spaceNeeded and g.spaceNeeded > g.spaceFree then extra = extra .. "  |cffff5050(space!)|r" end
    row.label:SetText(FullName(g.from, true) .. "  |cffffd100»|r  " .. FullName(g.to, true) .. extra)
    row.count:SetText("")
    row.where:SetText("")
    local note
    if g.cross then
      note = "|cffff5050Different faction: mail can't reach them|r"
    elseif g.from == ns.meKey then
      note = g.bankStacks and "|cff40ff40You're here.|r Bank items: use the Bank helper first, then mail." or "|cff40ff40You're here. Open a mailbox to send.|r"
    else
      note = "|cff9d9d9dLog in to " .. (ns.db.chars[g.from].name or "?") .. " to send|r"
    end
    row.note:SetText(note)
    return
  end
  local e = data.e
  row.stripe:SetShown(data.index % 2 == 0)
  row.icon:Show()
  row.icon:SetTexture(ns.ItemIcon(e.id))
  row.label:SetFontObject("GameFontHighlightSmall")
  row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.label:SetWidth(270)
  local name, q = ns.ItemName(e.id)
  row.label:SetText(QualityText(name, q))
  row.count:SetText("x" .. BreakUpLargeNumbers(e.bags + e.bank))
  local parts = {}
  if e.bags > 0 then parts[#parts + 1] = "bags " .. e.bags end
  if e.bank > 0 then parts[#parts + 1] = "bank " .. e.bank end
  row.where:SetText(table.concat(parts, " · "))
  row.note:SetText("")
end

local function BuildPlan(p)
  p.summary = Text(p, "GameFontHighlight")
  p.summary:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -38)
  p.summary:SetPoint("RIGHT", f, "RIGHT", -20, 0)
  p.summary:SetWordWrap(true)

  p.list = CreateList(p, InitPlanRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -6)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)

  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
end

local function RefreshPlan(p)
  local plan, skipped = ns.BuildPlan()
  local rows, idx, types, groupsHere = {}, 0, 0, 0
  for _, g in ipairs(plan) do
    for _, e in ipairs(g.items) do
      if e.bank > 0 then g.bankStacks = true end
    end
    rows[#rows + 1] = { kind = "group", g = g }
    if g.from == ns.meKey and not g.cross then groupsHere = groupsHere + 1 end
    for _, e in ipairs(g.items) do
      idx = idx + 1
      types = types + 1
      rows[#rows + 1] = { kind = "move", g = g, e = e, index = idx }
    end
  end
  SetListData(p.list, rows)
  p.empty:SetShown(#rows == 0)
  local anyHome = next(ns.db.rules.cat) or next(ns.db.rules.item)
  p.empty:SetText(anyHome and "|cff40ff40All set.|r Everything with a home is where it belongs." or "Set some homes in the Homes tab first.")
  local skippedText = skipped > 0 and ("  |cff9d9d9d%d cheap item type(s) left out: vendor them instead.|r"):format(skipped) or ""
  if #plan == 0 then
    p.summary:SetText("Nothing to move." .. skippedText)
  else
    p.summary:SetText(("%d item types should move in %d shipments.%s"):format(types, #plan,
      groupsHere > 0 and ("  |cff40ff40%d can be sent from this character.|r"):format(groupsHere) or "") .. skippedText)
  end
  local space, seen = {}, {}
  for _, g in ipairs(plan) do
    if g.spaceNeeded and g.spaceNeeded > g.spaceFree and not seen[g.to] then
      seen[g.to] = true
      space[#space + 1] = ("%s needs ~%d slots, has %d free"):format(ns.db.chars[g.to].name, g.spaceNeeded, g.spaceFree)
    end
  end
  if #space > 0 then
    f.status:SetText("|cffff5050Not enough space:|r " .. table.concat(space, "; ") .. ". Add bags/bank slots or an overflow banker.")
  else
    f.status:SetText("Mail between your own characters arrives instantly. Postage is 30 copper per attachment, up to 12 attachments per mail.")
  end
end

---------------------------------------------------------------------------
-- Mail: letters in every mailbox (with what to do before they expire) and the log of sent mail
---------------------------------------------------------------------------
local mailState = { view = "boxes" } -- "boxes" or "log"

local function ItemLinesTooltip(items, money)
  for id, n in pairs(items or {}) do
    local name, q = ns.ItemName(id)
    GameTooltip:AddDoubleLine("|T" .. ns.ItemIcon(id) .. ":14:14|t " .. QualityText(name, q), "x" .. n, 1, 1, 1, 1, 1, 1)
  end
  if money then GameTooltip:AddDoubleLine("Money", GetMoneyString(money, true), 1, 1, 1, 1, 1, 1) end
end

local function InitMailTabRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row.c1 = Text(row, "GameFontHighlightSmall")
    row.c1:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.c2 = Text(row, "GameFontHighlightSmall")
    row.c3 = Text(row, "GameFontHighlightSmall")
    row.c4 = Text(row, "GameFontHighlightSmall")
    row.c5 = Text(row, "GameFontDisableSmall", "RIGHT")
    row.c5:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row:SetScript("OnEnter", function(self)
      local d = self.data
      if d.kind == "group" then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if d.kind == "letter" then
        local l = d.letter
        GameTooltip:SetText(ns.TooltipCharName(d.key) .. "'s mailbox")
        if l.from then GameTooltip:AddLine("From " .. l.from .. (l.subject and l.subject ~= "" and (": " .. l.subject) or ""), 1, 1, 1) end
        GameTooltip:AddLine("Expires " .. date("%a %d %b, %H:%M", l.exp), 1, 0.82, 0)
        ItemLinesTooltip(l.items, l.money)
        if l.cod then GameTooltip:AddDoubleLine("COD", GetMoneyString(l.cod, true), 1, 0.4, 0.4, 1, 1, 1) end
        GameTooltip:AddLine(l.unknown and "Open this mailbox once to see each letter." or ns.LetterAdvice(l, d.key), 0.6, 0.6, 0.6, true)
      else
        local e = d.entry
        GameTooltip:SetText((e.kind == "returned" and "Returned " or "Sent ") .. date("%a %d %b %Y, %H:%M", e.t))
        GameTooltip:AddLine(ns.TooltipCharName(e.from) .. "  »  " .. (e.toKey and ns.TooltipCharName(e.toKey) or (e.to or "?")), 1, 1, 1)
        if e.subject and e.subject ~= "" then GameTooltip:AddLine(e.subject, 0.8, 0.8, 0.8, true) end
        ItemLinesTooltip(e.items, e.money)
        if e.cod then GameTooltip:AddDoubleLine("COD", GetMoneyString(e.cod, true), 1, 0.4, 0.4, 1, 1, 1) end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.data = data
  for _, fs in ipairs({ row.c2, row.c3, row.c4 }) do fs:ClearAllPoints() end
  if data.kind == "group" then
    row.stripe:Hide()
    row.c1:SetFontObject("GameFontNormal")
    row.c1:SetWidth(600)
    row.c1:SetText(data.text)
    row.c2:SetText(""); row.c3:SetText(""); row.c4:SetText(""); row.c5:SetText("")
    return
  end
  row.stripe:SetShown(data.index % 2 == 0)
  row.c1:SetFontObject("GameFontHighlightSmall")
  if data.kind == "letter" then
    local l = data.letter
    row.c1:SetWidth(44)
    row.c1:SetText(ns.FormatTimeLeft(ns.LetterSecondsLeft(l)))
    row.c2:SetPoint("LEFT", row, "LEFT", 56, 0); row.c2:SetWidth(150)
    row.c2:SetText(FullName(data.key, true))
    row.c3:SetPoint("LEFT", row, "LEFT", 212, 0); row.c3:SetWidth(170)
    row.c3:SetText(l.unknown and "|cff9d9d9d(from Syndicator)|r" or ("|cff9d9d9dfrom|r " .. (l.from or "?")))
    row.c4:SetPoint("LEFT", row, "LEFT", 388, 0); row.c4:SetWidth(250)
    row.c4:SetText(ns.LetterContents(l.items, l.money, 5))
    row.c5:SetWidth(250)
    local soon = ns.LetterSecondsLeft(l) <= ns.MAIL_REMIND_DAYS * 86400
    row.c5:SetText(l.unknown and "" or (soon and ("|cffffd100" .. ns.LetterAdvice(l, data.key) .. "|r") or ns.LetterAdvice(l, data.key)))
  else
    local e = data.entry
    row.c1:SetWidth(96)
    row.c1:SetText(date("%d %b %H:%M", e.t))
    row.c2:SetPoint("LEFT", row, "LEFT", 106, 0); row.c2:SetWidth(300)
    local to = e.toKey and FullName(e.toKey, true) or (e.to or "?")
    row.c2:SetText((e.kind == "returned" and "|cffffa040returned|r " or "") .. FullName(e.from, true) .. " |cffffd100»|r " .. to)
    row.c3:SetPoint("LEFT", row, "LEFT", 412, 0); row.c3:SetWidth(160)
    row.c3:SetText("|cff9d9d9d" .. (e.subject or "") .. "|r")
    row.c4:SetPoint("LEFT", row, "LEFT", 578, 0); row.c4:SetWidth(320)
    row.c4:SetText(ns.LetterContents(e.items, e.money, 6) .. (e.cod and ("  |cffff6060COD|r " .. GetMoneyString(e.cod, true)) or ""))
    row.c5:SetText("")
  end
end

local function BuildMailTab(p)
  p.summary = Text(p, "GameFontHighlight")
  p.summary:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -38)
  p.summary:SetPoint("RIGHT", f, "RIGHT", -300, 0)

  local function ViewButton(text, view, w)
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(text)
    b:SetScript("OnClick", function() mailState.view = view; UI.Refresh() end)
    return b
  end
  p.logBtn = ViewButton("Sent log", "log", 90)
  p.logBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -32)
  p.boxBtn = ViewButton("Mailboxes", "boxes", 90)
  p.boxBtn:SetPoint("RIGHT", p.logBtn, "LEFT", -4, 0)
  p.clear = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.clear:SetSize(80, 22)
  p.clear:SetPoint("RIGHT", p.boxBtn, "LEFT", -12, 0)
  p.clear:SetText("Clear log")
  p.clear:SetScript("OnClick", function() StaticPopup_Show("BANKDISTRO_CLEAR_MAIL_LOG") end)

  p.list = CreateList(p, InitMailTabRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -6)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)

  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
end

StaticPopupDialogs["BANKDISTRO_CLEAR_MAIL_LOG"] = {
  text = "Clear the whole mail log?",
  button1 = YES,
  button2 = NO,
  OnAccept = function() ns.ClearMailLog() end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

local function RefreshMailTab(p)
  local rows = {}
  local boxes = mailState.view ~= "log"
  p.boxBtn:SetEnabled(not boxes)
  p.logBtn:SetEnabled(boxes)
  p.clear:SetShown(not boxes and #ns.db.mailLog > 0)
  if boxes then
    local now, groups = time(), {}
    local soon, week = ns.MAIL_POPUP_DAYS * 86400, ns.MAIL_REMIND_DAYS * 86400
    local nSoon, nWeek = 0, 0
    for _, r in ipairs(ns.AllLetters()) do
      local left = r.letter.exp - now
      local g = left <= soon and 1 or left <= week and 2 or 3
      if g == 1 then nSoon = nSoon + 1 elseif g == 2 then nWeek = nWeek + 1 end
      groups[g] = groups[g] or {}
      table.insert(groups[g], r)
    end
    local TITLES = {
      ("|cffff4040Expires within %d days|r"):format(ns.MAIL_POPUP_DAYS),
      ("|cffffa040Expires within %d days: send it around again|r"):format(ns.MAIL_REMIND_DAYS),
      "Later",
    }
    local idx = 0
    for g = 1, 3 do
      if groups[g] then
        rows[#rows + 1] = { kind = "group", text = TITLES[g] .. "  |cff9d9d9d(" .. #groups[g] .. ")|r" }
        for _, r in ipairs(groups[g]) do
          idx = idx + 1
          rows[#rows + 1] = { kind = "letter", key = r.key, letter = r.letter, index = idx }
        end
      end
    end
    p.summary:SetText(idx == 0 and "No mail with items or money in any recorded mailbox." or
      ("%d letter(s) in your mailboxes.  %s%s"):format(idx,
        nSoon > 0 and ("|cffff4040%d expire within %d days.|r  "):format(nSoon, ns.MAIL_POPUP_DAYS) or "",
        nWeek > 0 and ("|cffffa040%d within %d days.|r"):format(nWeek, ns.MAIL_REMIND_DAYS) or ""))
    p.empty:SetText("|cff40ff40No letters waiting.|r Open a character's mailbox to record its letters.")
    f.status:SetText("Returning a letter from one of your characters is free and gives it 30 days again. The mailbox helper does it in one click.")
  else
    local log = ns.db.mailLog
    for i = #log, 1, -1 do
      rows[#rows + 1] = { kind = "log", entry = log[i], index = #log - i + 1 }
    end
    p.summary:SetText(("%d mail(s) logged (the last 500 are kept)."):format(#log))
    p.empty:SetText("Nothing sent yet. Every mail you send or return from now on is logged here.")
    f.status:SetText("Hover a line for its full contents.")
  end
  SetListData(p.list, rows)
  p.empty:SetShown(#rows == 0)
end

---------------------------------------------------------------------------
-- Amount dialogs: keep limits, hold amounts
---------------------------------------------------------------------------
-- A small dialog asking for a number. opts: title, text, current, clearText, onSave(n or nil)
local amountDialog
function UI.OpenAmountDialog(opts)
  if not amountDialog then
    local d = CreateFrame("Frame", "BankDistroCapDialog", UIParent, "ButtonFrameTemplate")
    ButtonFrameTemplate_HidePortrait(d)
    d:SetSize(360, 170)
    d:SetPoint("CENTER", 0, 120)
    d:SetFrameStrata("DIALOG")
    d:EnableMouse(true)
    tinsert(UISpecialFrames, "BankDistroCapDialog")
    d.text = Text(d, "GameFontHighlight")
    d.text:SetPoint("TOPLEFT", d.Inset, "TOPLEFT", 10, -8)
    d.text:SetPoint("RIGHT", d.Inset, "RIGHT", -10, 0)
    d.text:SetWordWrap(true)
    d.edit = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
    d.edit:SetSize(110, 22)
    d.edit:SetPoint("TOPLEFT", d.text, "BOTTOMLEFT", 6, -8)
    d.edit:SetNumeric(true)
    d.edit:SetAutoFocus(false)
    local function Save()
      d.opts.onSave(tonumber(d.edit:GetText()))
      d:Hide()
    end
    d.edit:SetScript("OnEnterPressed", Save)
    d.edit:SetScript("OnEscapePressed", function() d:Hide() end)
    d.save = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    d.save:SetSize(90, 22)
    d.save:SetPoint("BOTTOMRIGHT", -6, 4)
    d.save:SetText(SAVE or "Save")
    d.save:SetScript("OnClick", Save)
    d.clear = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    d.clear:SetSize(90, 22)
    d.clear:SetPoint("RIGHT", d.save, "LEFT", -4, 0)
    d.clear:SetScript("OnClick", function() d.opts.onSave(nil); d:Hide() end)
    amountDialog = d
  end
  local d = amountDialog
  d.opts = opts
  if d.SetTitle then d:SetTitle(opts.title) elseif d.TitleText then d.TitleText:SetText(opts.title) end
  d.text:SetText(opts.text)
  d.clear:SetText(opts.clearText)
  d.edit:SetText(opts.current and tostring(opts.current) or "")
  d:Show()
  d.edit:SetFocus()
  d.edit:HighlightText()
end

function UI.OpenCapDialog(id)
  local name, q = ns.ItemName(id)
  UI.OpenAmountDialog({
    title = "Keep limit",
    text = ("Keep at most how many %s across all characters?\nEverything above goes on the Sell list."):format(QualityText(name, q)),
    current = ns.db.rules.cap[id],
    clearText = "No limit",
    onSave = function(n) ns.SetCap(id, n) end,
  })
end

function UI.OpenHoldDialog(key, id)
  local name, q = ns.ItemName(id)
  local n = ns.HoldAmount(key, id)
  UI.OpenAmountDialog({
    title = "Keep on " .. (ns.db.chars[key].name or "?"),
    text = ("Keep how many %s on %s?\nOnly the rest is mailed to its home (the bags keep theirs first)."):format(
      QualityText(name, q), FullName(key, true)),
    current = n > 0 and n or nil,
    clearText = "Keep none",
    onSave = function(v) ns.SetHold(key, id, v) end,
  })
end

---------------------------------------------------------------------------
-- Sell tab: surplus above keep-limits
---------------------------------------------------------------------------
local SL = { total = 290, keep = 370, surplus = 470, value = 550, seller = 660 }

local function InitSellRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 6, 0)
    row.name = Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetWidth(250)
    row.total = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.total:SetPoint("LEFT", SL.total, 0)
    row.total:SetWidth(64)
    row.keep = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.keep:SetSize(80, 20)
    row.keep:SetPoint("LEFT", SL.keep, 0)
    row.keep:SetScript("OnClick", function(self) UI.OpenCapDialog(self:GetParent().data.id) end)
    row.surplus = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.surplus:SetPoint("LEFT", SL.surplus, 0)
    row.surplus:SetWidth(64)
    row.value = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.value:SetPoint("LEFT", SL.value, 0)
    row.value:SetWidth(90)
    row.seller = Text(row, "GameFontHighlightSmall")
    row.seller:SetPoint("LEFT", SL.seller, 0)
    row.seller:SetWidth(220)
    row:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.data.id)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
  end
  row.data = data
  row.stripe:SetShown(data.index % 2 == 0)
  row.icon:SetTexture(ns.ItemIcon(data.id))
  row.name:SetText(QualityText(data.name, data.quality))
  row.total:SetText(BreakUpLargeNumbers(data.total))
  row.keep:SetText(BreakUpLargeNumbers(data.cap))
  row.surplus:SetText(data.surplus > 0 and ("|cffffd100" .. BreakUpLargeNumbers(data.surplus) .. "|r") or "|cff505050-|r")
  row.value:SetText(data.surplus > 0 and ns.ShortMoney(data.value) or "")
  if not ns.SellChar() then
    row.seller:SetText(data.surplus > 0 and "|cff9d9d9dpick an auction character|r" or "")
  elseif data.toSend > 0 then
    row.seller:SetText(("|cffffa040%s still to send|r · %s there"):format(BreakUpLargeNumbers(data.toSend), BreakUpLargeNumbers(data.sellerHas)))
  elseif data.sellerHas > 0 then
    row.seller:SetText(("|cff40ff40%s at auction character|r"):format(BreakUpLargeNumbers(data.sellerHas)))
  else
    row.seller:SetText("")
  end
end

local function BuildSell(p)
  local label = Text(p, "GameFontNormal")
  label:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -38)
  label:SetText("Auction character:")
  local dd = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
  dd:SetWidth(230)
  dd:SetPoint("LEFT", label, "RIGHT", 8, 0)
  dd:SetDefaultText("Choose...")
  dd:SetupMenu(function(_, root)
    local function IsSel(k) return ns.db.ui.sellChar == k end
    local function SetSel(k) ns.db.ui.sellChar = k; ns.Changed() end
    root:CreateRadio(NONE_TEXT, function() return ns.db.ui.sellChar == nil end, function() SetSel(nil) end)
    for _, key in ipairs(ns.SortedChars(false, false, true)) do
      root:CreateRadio(FullName(key, true), IsSel, SetSel, key)
    end
  end)
  p.dd = dd

  -- gold routing: everything above the reserve goes to one character
  local goldLabel = Text(p, "GameFontNormal")
  goldLabel:SetPoint("LEFT", dd, "RIGHT", 24, 0)
  goldLabel:SetText("Gold character:")
  local gdd = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
  gdd:SetWidth(200)
  gdd:SetPoint("LEFT", goldLabel, "RIGHT", 8, 0)
  gdd:SetDefaultText(NONE_TEXT)
  gdd:SetupMenu(function(_, root)
    local function IsSel(k) return ns.db.ui.goldChar == k end
    local function SetSel(k) ns.db.ui.goldChar = k; ns.Changed() end
    root:CreateRadio(NONE_TEXT, function() return ns.db.ui.goldChar == nil end, function() SetSel(nil) end)
    for _, key in ipairs(ns.SortedChars(false, false, true)) do
      root:CreateRadio(FullName(key, true), IsSel, SetSel, key)
    end
  end)
  p.gdd = gdd
  local keepLabel = Text(p, "GameFontHighlightSmall")
  keepLabel:SetPoint("LEFT", gdd, "RIGHT", 12, 0)
  keepLabel:SetText("each keeps")
  local reserve = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  reserve:SetSize(60, 20)
  reserve:SetPoint("LEFT", keepLabel, "RIGHT", 10, 0)
  reserve:SetNumeric(true)
  reserve:SetAutoFocus(false)
  local function SaveReserve(self)
    ns.db.ui.goldReserve = (tonumber(self:GetText()) or 0) * 10000
    self:ClearFocus()
    ns.Changed()
  end
  reserve:SetScript("OnEnterPressed", SaveReserve)
  reserve:SetScript("OnEditFocusLost", SaveReserve)
  reserve:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  reserve:SetScript("OnShow", function(self) self:SetText(tostring(math.floor((ns.db.ui.goldReserve or 0) / 10000))) end)
  reserve:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Gold routing")
    GameTooltip:AddLine("At a mailbox, every other character can send everything above this many gold to the gold character (Gold button, Send all, or automatic sending).", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  reserve:SetScript("OnLeave", GameTooltip_Hide)
  local g = Text(p, "GameFontHighlightSmall")
  g:SetPoint("LEFT", reserve, "RIGHT", 4, 0)
  g:SetText("gold")

  local hdr = CreateFrame("Frame", nil, p)
  hdr:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -4)
  hdr:SetSize(LIST_W, 20)
  HeaderLabel(hdr, "Item", 30)
  HeaderLabel(hdr, "Owned", SL.total, 64, "RIGHT")
  HeaderLabel(hdr, "Keep", SL.keep, 80, "CENTER")
  HeaderLabel(hdr, "Surplus", SL.surplus, 64, "RIGHT")
  HeaderLabel(hdr, "Worth", SL.value, 90, "RIGHT")
  HeaderLabel(hdr, "Auction character", SL.seller)

  p.list = CreateList(p, InitSellRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -27)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)

  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
  p.empty:SetText("No keep limits yet.\nRight-click an item in Overview » Set keep limit.")
end

local function RefreshSell(p)
  if p.dd.GenerateMenu then p.dd:GenerateMenu() end
  if p.gdd.GenerateMenu then p.gdd:GenerateMenu() end
  local agg = ns.Aggregate()
  local seller = ns.SellChar()
  local rows, worth = {}, 0
  for id, cap in pairs(ns.db.rules.cap) do
    local it = agg[id]
    local total = it and it.total or 0
    local sellerHas = (seller and it and it.counts[seller]) and it.counts[seller].total or 0
    local surplus = math.max(0, total - cap)
    local name, quality = ns.ItemName(id)
    local r = { id = id, name = name, quality = quality, total = total, cap = cap, surplus = surplus,
      sellerHas = sellerHas, toSend = math.max(0, surplus - sellerHas), value = ns.Value(id, surplus) }
    worth = worth + r.value
    rows[#rows + 1] = r
  end
  table.sort(rows, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return a.name < b.name
  end)
  for i, r in ipairs(rows) do r.index = i end
  SetListData(p.list, rows)
  p.empty:SetShown(#rows == 0)
  f.status:SetText(("%d item(s) with a keep limit · surplus worth %s%s"):format(#rows, ns.ShortMoney(worth),
    ns.HasPrices() and "" or " (vendor prices; install Auctionator for AH values)"))
end

---------------------------------------------------------------------------
-- Characters tab
---------------------------------------------------------------------------
local CH = { show = 4, name = 32, level = 225, gold = 262, worth = 382, free = 497, bags = 592, bank = 660, mail = 728, source = 796 }

StaticPopupDialogs["BANKDISTRO_FORGET_CHAR"] = {
  text = "Forget %s?\n\nIts recorded items and any homes pointing to it are removed. Logging in again records it anew.",
  button1 = YES,
  button2 = NO,
  OnAccept = function(_, key) ns.DeleteChar(key) end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

local function FreeText(space)
  if not space then return "|cff505050?|r" end
  if space.free < 5 then return "|cffff5050" .. space.free .. "|r" end
  if space.free < 15 then return "|cffffa040" .. space.free .. "|r" end
  return tostring(space.free)
end

local function CharRowOnEnter(row)
  local key = row.data.key
  local c = ns.db.chars[key]
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(FullName(key, true))
  if c.isGuild then
    GameTooltip:AddLine("Guild bank", 0.25, 1, 0.25)
    if c.bankSpace then GameTooltip:AddDoubleLine("Slots free", ("%d / %d"):format(c.bankSpace.free, c.bankSpace.total), 1, 0.82, 0, 1, 1, 1) end
    GameTooltip:AddLine("Counted everywhere, but never a home or a mail sender (mail can't reach a guild bank).", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Click: view its tabs slot by slot", 0.25, 0.8, 1)
    GameTooltip:Show()
    return
  end
  GameTooltip:AddLine(ns.ProfessionText(c) or "Professions: log in once to record them", 1, 1, 1, true)
  local counts = ns.KnownRecipeCounts(c)
  for skill, n in pairs(counts) do
    local scanned = c.recipesScanned and c.recipesScanned[skill]
    GameTooltip:AddDoubleLine(("%s recipes known"):format(ns.SKILL_NAMES[skill] or skill), n .. (scanned and "" or " |cff9d9d9d(open its window for all)|r"), 1, 0.82, 0, 1, 1, 1)
  end
  if c.bagSpace then GameTooltip:AddDoubleLine("Bag slots free", ("%d / %d"):format(c.bagSpace.free, c.bagSpace.total), 1, 0.82, 0, 1, 1, 1) end
  if c.bankSpace then GameTooltip:AddDoubleLine("Bank slots free", ("%d / %d"):format(c.bankSpace.free, c.bankSpace.total), 1, 0.82, 0, 1, 1, 1) end
  local days = ns.MailDaysLeft(c)
  if days then GameTooltip:AddDoubleLine("Oldest mail expires in", days .. " day(s)", 1, 0.82, 0, days <= 5 and 1 or 1, days <= 5 and 0.3 or 1, days <= 5 and 0.3 or 1) end
  if ns.IsStale(c) then GameTooltip:AddLine("Bank not opened for 7+ days: counts may be out of date.", 1, 0.6, 0.2, true) end
  GameTooltip:AddLine("Click: view bags and bank slot by slot", 0.25, 0.8, 1)
  GameTooltip:Show()
end

local function InitCharRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    local function Col(x, w, justify)
      local fs = Text(row, "GameFontHighlightSmall", justify)
      fs:SetPoint("LEFT", x, 0)
      fs:SetWidth(w)
      return fs
    end
    row.name = Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", CH.name, 0)
    row.name:SetWidth(190)
    row.show = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.show:SetSize(22, 22)
    row.show:SetPoint("LEFT", CH.show, 0)
    row.show:SetScript("OnClick", function(self)
      ns.SetHidden(self:GetParent().data.key, not self:GetChecked())
    end)
    row.show:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Show in BankDistro")
      GameTooltip:AddLine("Unchecked: this character is left out of Overview, Homes, Plan, Sell, tooltips and warnings. It is still recorded when you log in, so you can switch it back on any time.", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    row.show:SetScript("OnLeave", GameTooltip_Hide)
    row.level = Col(CH.level, 32, "CENTER")
    row.gold = Col(CH.gold, 115, "RIGHT")
    row.worth = Col(CH.worth, 105, "RIGHT")
    row.free = Col(CH.free, 90, "CENTER")
    row.bags = Col(CH.bags, 66, "CENTER")
    row.bank = Col(CH.bank, 66, "CENTER")
    row.mail = Col(CH.mail, 66, "CENTER")
    row.source = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.source:SetSize(22, 22)
    row.source:SetPoint("LEFT", CH.source + 10, 0)
    row.source:SetScript("OnClick", function(self)
      local c = ns.db.chars[self:GetParent().data.key]
      c.ignoreSource = not self:GetChecked() or nil
      ns.Changed()
    end)
    row.source:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Sends items")
      GameTooltip:AddLine("Checked: this character mails items with a home elsewhere to that home.", 1, 1, 1, true)
      GameTooltip:AddLine("Unchecked: it keeps what it carries, e.g. a crafter main that needs its own mats.", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    row.source:SetScript("OnLeave", GameTooltip_Hide)
    row.forget = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.forget:SetSize(60, 20)
    row.forget:SetPoint("RIGHT", -6, 0)
    row.forget:SetText("Forget")
    row.forget:SetScript("OnClick", function(self)
      local key = self:GetParent().data.key
      StaticPopup_Show("BANKDISTRO_FORGET_CHAR", key, nil, key)
    end)
    row:SetScript("OnEnter", CharRowOnEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self) ns.OpenViewer(self.data.key) end)
  end
  local key = data.key
  local c = ns.db.chars[key]
  row.data = data
  row.stripe:SetShown(data.index % 2 == 0)
  local hidden = ns.IsHidden(key)
  row.show:SetChecked(not hidden)
  row.name:SetText(FullName(key, true) .. (key == ns.meKey and " |cff9d9d9d(you)|r" or "") .. (hidden and " |cff9d9d9d(hidden)|r" or ""))
  for _, fs in ipairs({ row.name, row.level, row.gold, row.worth, row.free, row.bags, row.bank, row.mail }) do
    fs:SetAlpha(hidden and 0.45 or 1)
  end
  row.source:SetEnabled(not hidden)
  row.level:SetText(c.isGuild and "|cff40ff40G|r" or c.level or "")
  row.gold:SetText(c.money and Money(c.money) or "")
  row.worth:SetText(ns.ShortMoney(data.worth))
  row.free:SetText(FreeText(c.bagSpace) .. " · " .. FreeText(c.bankSpace))
  row.bags:SetText(c.bagsSource and "|cff9d9d9dSyndicator|r" or Age(c.bagsScanned))
  row.bank:SetText(c.bankSource and "|cff9d9d9dSyndicator|r" or Age(c.bankScanned))
  local days = ns.MailDaysLeft(c)
  if days and days <= 5 then
    row.mail:SetText(("|cffff5050expires %dd|r"):format(days))
  else
    row.mail:SetText(c.mailSource and "|cff9d9d9dSyndicator|r" or Age(c.mailScanned))
  end
  row.source:SetChecked(not c.ignoreSource)
  row.source:SetShown(not c.isGuild)
  if c.isGuild then row.bags:SetText("|cff505050-|r"); row.mail:SetText("|cff505050-|r") end
  row.forget:SetEnabled(key ~= ns.meKey)
end

local function BuildChars(p)
  local intro = Text(p, "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -36)
  intro:SetPoint("RIGHT", f, "RIGHT", -20, 0)
  intro:SetWordWrap(true)
  intro:SetText("Each character is recorded when you log in. Bank contents are recorded whenever you open that character's bank, mail whenever you open a mailbox. Hover a row for professions and slots.")

  local hdr = CreateFrame("Frame", nil, p)
  hdr:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -4)
  hdr:SetSize(LIST_W, 20)
  HeaderLabel(hdr, "Show", CH.show - 2, 30, "CENTER")
  HeaderLabel(hdr, "Character", CH.name)
  HeaderLabel(hdr, "Lvl", CH.level, 32, "CENTER")
  HeaderLabel(hdr, "Gold", CH.gold, 115, "RIGHT")
  HeaderLabel(hdr, "Items worth", CH.worth, 105, "RIGHT")
  HeaderLabel(hdr, "Free bag · bank", CH.free, 90, "CENTER")
  HeaderLabel(hdr, "Bags", CH.bags, 66, "CENTER")
  HeaderLabel(hdr, "Bank", CH.bank, 66, "CENTER")
  HeaderLabel(hdr, "Mail", CH.mail, 66, "CENTER")
  HeaderLabel(hdr, "Sends", CH.source, 44, "CENTER")

  p.list = CreateList(p, InitCharRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -27)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)
end

local function RefreshChars(p)
  local rows, gold, worth, shown = {}, 0, 0, 0
  for i, key in ipairs(ns.SortedChars(false, true)) do
    local w = ns.CharValue(key)
    rows[#rows + 1] = { key = key, index = i, worth = w }
    if not ns.IsHidden(key) then
      shown = shown + 1
      gold = gold + (ns.db.chars[key].money or 0)
      worth = worth + w
    end
  end
  SetListData(p.list, rows)
  local hiddenText = shown < #rows and ("  (%d hidden)"):format(#rows - shown) or ""
  f.status:SetText(("%d characters%s  ·  %s gold  ·  %s in items"):format(shown, hiddenText, Money(gold), ns.ShortMoney(worth)))
end

---------------------------------------------------------------------------
-- Items tab: everything you own as icons, grouped by category
---------------------------------------------------------------------------
local ICON, ICON_GAP, HEAD_H = 36, 5, 26
local PER_ROW = math.floor((LIST_W - 8) / (ICON + ICON_GAP))
local itemsState = { search = "", collapsed = {}, group = "cat" }

local function ShortCount(n)
  if n >= 100000 then return math.floor(n / 1000) .. "k" end
  if n >= 10000 then return ("%.1fk"):format(n / 1000) end
  return tostring(n)
end

local function IconOnEnter(b)
  local it = b.item
  if not it then return end
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(it.id)
  if not ns.db.ui.tooltip then ns.AddTooltipLines(GameTooltip, it.id) end
  GameTooltip:Show()
end

local function IconOnClick(b, button)
  local it = b.item
  if not it then return end
  if button == "RightButton" then UI.ItemMenu(b, it.id, it.name); return end
  local link = ns.ItemLink(it.id)
  if link and (IsShiftKeyDown() or IsControlKeyDown()) then HandleModifiedItemClick(link) end
end

local function GetIconButton(row, i)
  row.icons = row.icons or {}
  local b = row.icons[i]
  if b then return b end
  b = CreateFrame("Button", nil, row)
  b:SetSize(ICON, ICON)
  b:SetPoint("TOPLEFT", row, "TOPLEFT", 4 + (i - 1) * (ICON + ICON_GAP), 0)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.border = b:CreateTexture(nil, "OVERLAY")
  b.border:SetAllPoints()
  b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b.count:SetJustifyH("RIGHT")
  b.flag = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.flag:SetPoint("TOPLEFT", 2, -1)
  b.flag:SetText("|cffffa040!|r")
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnEnter", IconOnEnter)
  b:SetScript("OnLeave", GameTooltip_Hide)
  b:SetScript("OnClick", IconOnClick)
  row.icons[i] = b
  return b
end

local function InitIconRow(row, data)
  if not row.built then
    row.built = true
    row:RegisterForClicks("LeftButtonUp")
    row.toggle = row:CreateTexture(nil, "ARTWORK")
    row.toggle:SetSize(14, 14)
    row.toggle:SetPoint("LEFT", 4, -2)
    row.title = Text(row, "GameFontNormal")
    row.title:SetPoint("LEFT", row.toggle, "RIGHT", 6, 0)
    row.info = Text(row, "GameFontDisableSmall", "RIGHT")
    row.info:SetPoint("RIGHT", -8, -2)
    row.line = row:CreateTexture(nil, "ARTWORK")
    row.line:SetColorTexture(1, 0.82, 0, 0.25)
    row.line:SetHeight(1)
    row.line:SetPoint("BOTTOMLEFT", 2, 2)
    row.line:SetPoint("BOTTOMRIGHT", -2, 2)
    row:SetScript("OnClick", function(self)
      local d = self.data
      if d and d.kind == "head" then
        itemsState.collapsed[d.key] = not itemsState.collapsed[d.key] or nil
        UI.Refresh()
      end
    end)
  end
  row.data = data
  local head = data.kind == "head"
  row.toggle:SetShown(head); row.title:SetShown(head); row.info:SetShown(head); row.line:SetShown(head)
  row:EnableMouse(head)
  if head then
    row.toggle:SetTexture(itemsState.collapsed[data.key] and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    row.title:SetText(data.parent and (data.label .. "  |cff808080" .. data.parent .. "|r") or data.label)
    row.info:SetText((data.extra and (data.extra .. "   ") or "") .. ("%d item(s) · %s · %s"):format(data.count, BreakUpLargeNumbers(data.total), ns.ShortMoney(data.worth)))
  end
  local items = data.items or {}
  for i = 1, math.max(#items, row.icons and #row.icons or 0) do
    local it = items[i]
    if it then
      local b = GetIconButton(row, i)
      b.item = it
      b.icon:SetTexture(ns.ItemIcon(it.id))
      local qc = it.quality and it.quality >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[it.quality]
      if qc then b.border:SetVertexColor(qc.r, qc.g, qc.b); b.border:Show() else b.border:Hide() end
      b.icon:SetDesaturated(it.quality == 0)
      b.count:SetText(it.total > 1 and ShortCount(it.total) or "")
      local flag
      if it.misplaced then flag = "|cffffa040!|r"
      elseif it.recipe == "learn" then flag = "|cff40ff40+|r"
      elseif it.recipe == "known" then flag = "|A:common-icon-checkmark:12:12|a"
      elseif it.noProf then flag = "|cffff6060x|r" end
      b.flag:SetText(flag or "")
      b.flag:SetShown(flag ~= nil)
      b:Show()
    elseif row.icons[i] then
      row.icons[i].item = nil
      row.icons[i]:Hide()
    end
  end
end

local function BuildItems(p)
  local search = CreateFrame("EditBox", nil, p, "SearchBoxTemplate")
  search:SetSize(190, 20)
  search:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -33)
  search:HookScript("OnTextChanged", function(self)
    itemsState.search = self:GetText() or ""
    UI.Refresh()
  end)

  local fac = CreateCheck(p, "All factions", "Also count items on characters of the other faction.", function(v)
    ns.db.ui.allFactions = v
    UI.Refresh()
  end)
  local grp = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
  grp:SetWidth(190)
  grp:SetPoint("LEFT", search, "RIGHT", 10, 0)
  grp:SetupMenu(function(_, root)
    local function IsSel(v) return itemsState.group == v end
    local function SetSel(v) itemsState.group = v; wipe(itemsState.collapsed); UI.Refresh() end
    root:CreateRadio("Group by category", IsSel, SetSel, "cat")
    root:CreateRadio("Group by profession", IsSel, SetSel, "prof")
  end)
  p.grp = grp
  fac:SetPoint("LEFT", grp, "RIGHT", 12, 0)
  p.facCheck = fac

  local function Bulk(label, collapse)
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(100, 22)
    b:SetText(label)
    b:SetScript("OnClick", function()
      wipe(itemsState.collapsed)
      if collapse then
        for _, cat in ipairs(UI.DiscoverCategories()) do itemsState.collapsed[cat.key] = true end
        for _, pr in ipairs(ns.ReagentProfessions()) do itemsState.collapsed["prof:" .. pr.skill] = true end
        itemsState.collapsed["prof:none"] = true
      end
      UI.Refresh()
    end)
    return b
  end
  local expand = Bulk("Expand all", false)
  expand:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -31)
  local collapse = Bulk("Collapse all", true)
  collapse:SetPoint("RIGHT", expand, "LEFT", -4, 0)

  local box = CreateFrame("Frame", nil, p, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, p, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtentCalculator(function(_, data)
    return data.kind == "head" and HEAD_H or (ICON + ICON_GAP)
  end)
  view:SetElementInitializer("Button", InitIconRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  box:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -6)
  box:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)
  p.list = box

  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
end

local function RefreshItems(p)
  p.facCheck:SetChecked(ns.db.ui.allFactions)
  local filter = {}
  for _, k in ipairs(ns.SortedChars(not ns.db.ui.allFactions)) do filter[k] = true end

  local q = itemsState.search:lower()
  local groups, nItems, worth = {}, 0, 0
  for id, it in pairs(ns.Aggregate(filter)) do
    local name, quality = ns.ItemName(id)
    if q == "" or name:lower():find(q, 1, true) then
      local v = ns.Value(id, it.total, it.bound)
      local entry = { id = id, name = name, quality = quality, total = it.total, misplaced = ns.IsMisplaced(it), noProf = ns.HomeLacksProfession(id) }
      local spell = ns.RecipeForItem(id)
      if spell then
        local st = ns.RecipeStatus(spell)
        entry.recipe = #st.known > 0 and "known" or #st.canLearn > 0 and "learn" or nil
      end
      local keys = {}
      if itemsState.group == "prof" then
        for _, u in ipairs(ns.ItemUses(id) or {}) do keys[#keys + 1] = "prof:" .. u.skill end
        if #keys == 0 then keys[1] = "prof:none" end
      else
        keys[1] = ns.ItemCategory(id) or "?"
      end
      for _, key in ipairs(keys) do
        local g = groups[key]
        if not g then
          if itemsState.group == "prof" then
            local skill = tonumber(key:sub(6))
            g = { kind = "head", key = key, label = skill and (ns.SKILL_NAMES[skill] or ("Skill " .. skill)) or "Not used in crafting",
              classID = skill and 0 or 1, list = {}, count = 0, total = 0, worth = 0 }
            if skill then
              local who = ns.CharsWithSkill(skill)
              local names = {}
              for j = 1, math.min(3, #who) do names[#names + 1] = ns.TooltipCharName(who[j].key) .. " " .. who[j].rank end
              g.extra = #names > 0 and table.concat(names, ", ") or "|cffff6060none of your characters|r"
            end
          else
            local label, parent, classID = ns.CategoryName(key)
            g = { kind = "head", key = key, label = label or key, parent = parent, classID = classID or 99, list = {}, count = 0, total = 0, worth = 0 }
          end
          groups[key] = g
        end
        g.list[#g.list + 1] = entry
        g.count, g.total, g.worth = g.count + 1, g.total + it.total, g.worth + v
      end
      nItems, worth = nItems + 1, worth + v
    end
  end

  local sorted = {}
  for _, g in pairs(groups) do sorted[#sorted + 1] = g end
  table.sort(sorted, function(a, b)
    if itemsState.group == "prof" then
      if a.classID ~= b.classID then return a.classID < b.classID end
      return a.label < b.label
    end
    local oa, ob = CLASS_ORDER[a.classID] or (50 + a.classID), CLASS_ORDER[b.classID] or (50 + b.classID)
    if oa ~= ob then return oa < ob end
    return a.label < b.label
  end)

  local rows = {}
  for _, g in ipairs(sorted) do
    rows[#rows + 1] = g
    if not itemsState.collapsed[g.key] then
      table.sort(g.list, function(a, b)
        if (a.quality or 1) ~= (b.quality or 1) then return (a.quality or 1) > (b.quality or 1) end
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
      end)
      for i = 1, #g.list, PER_ROW do
        local chunk = {}
        for j = i, math.min(i + PER_ROW - 1, #g.list) do chunk[#chunk + 1] = g.list[j] end
        rows[#rows + 1] = { kind = "icons", items = chunk }
      end
    end
  end
  SetListData(p.list, rows)
  p.empty:SetText(nItems == 0 and (q ~= "" and "No items match." or "No items recorded yet. Log in on your characters and open their banks.") or "")
  p.grp:GenerateMenu()
  f.status:SetText(("%d items in %d groups · %s  ·  click a heading to fold it  ·  |cffffa040!|r = should move  ·  |cffff6060x|r = home lacks the profession  ·  |cff40ff40+|r = recipe one of yours can learn  ·  |A:common-icon-checkmark:12:12|a = recipe already known"):format(nItems, #sorted, ns.ShortMoney(worth)))
end

---------------------------------------------------------------------------
-- Recipes tab: every recipe of a profession, who knows it, who can learn it
---------------------------------------------------------------------------
local RC = { name = 4, skill = 300, known = 350, learn = 590 }
local recipeState = { skill = nil, search = "", show = "all" }

local function OwnersText(agg, itemID)
  local it = itemID > 0 and agg[itemID]
  if not it then return nil end
  local t = {}
  for key, cc in pairs(it.counts) do t[#t + 1] = ns.TooltipCharName(key) .. (cc.total > 1 and (" x" .. cc.total) or "") end
  table.sort(t)
  return table.concat(t, ", ")
end

local function RecipeRowOnEnter(row)
  local d = row.data
  if not d then return end
  local r = ns.Recipe(d.spell)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if r[3] > 0 then GameTooltip:SetItemByID(r[3]) else GameTooltip:SetText(ns.RecipeName(d.spell)) end
  GameTooltip:AddLine(" ")
  ns.AddRecipeLines(GameTooltip, d.spell)
  if #r[6] > 0 then
    GameTooltip:AddLine("Reagents (yours in total)", 1, 0.82, 0)
    local agg = UI.recipeAgg or {}
    for i = 1, #r[6], 2 do
      local id, need = r[6][i], r[6][i + 1]
      local have = agg[id] and agg[id].total or 0
      local name, q = ns.ItemName(id)
      GameTooltip:AddDoubleLine("  " .. need .. "x " .. QualityText(name, q), have > 0 and BreakUpLargeNumbers(have) or "|cff808080none|r", 1, 1, 1, 1, 1, 1)
    end
  end
  if d.times and d.times > 0 then
    GameTooltip:AddLine(("Your materials (all characters) are enough for %d."):format(d.times), 0.25, 1, 0.25)
  end
  if r[4] > 0 then
    local owners = OwnersText(UI.recipeAgg or {}, r[4])
    GameTooltip:AddLine(owners and ("Recipe item owned by " .. owners) or "Taught by a recipe item you don't own", 0.6, 0.8, 1, true)
  else
    GameTooltip:AddLine("Taught by the profession trainer", 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

local function InitRecipeRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row:RegisterForClicks("LeftButtonUp")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", RC.name, 0)
    row.name = Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetWidth(RC.skill - RC.name - 30)
    row.skill = Text(row, "GameFontHighlightSmall", "CENTER")
    row.skill:SetPoint("LEFT", RC.skill, 0)
    row.skill:SetWidth(40)
    row.known = Text(row, "GameFontHighlightSmall")
    row.known:SetPoint("LEFT", RC.known, 0)
    row.known:SetWidth(RC.learn - RC.known - 10)
    row.learn = Text(row, "GameFontHighlightSmall")
    row.learn:SetPoint("LEFT", RC.learn, 0)
    row.learn:SetPoint("RIGHT", -6, 0)
    row:SetScript("OnEnter", RecipeRowOnEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self)
      local r = self.data and ns.Recipe(self.data.spell)
      local link = r and r[3] > 0 and ns.ItemLink(r[3])
      if link and (IsShiftKeyDown() or IsControlKeyDown()) then HandleModifiedItemClick(link) end
    end)
  end
  row.data = data
  row.stripe:SetShown(data.index % 2 == 0)
  local r = ns.Recipe(data.spell)
  row.icon:SetTexture(ns.RecipeIcon(data.spell))
  local q = r[3] > 0 and select(2, ns.ItemName(r[3])) or nil
  row.name:SetText(QualityText(ns.RecipeName(data.spell), q))
  row.skill:SetText(r[2])
  local st = data.status
  local names = {}
  for _, k in ipairs(st.known) do names[#names + 1] = ns.TooltipCharName(k) end
  local craft = (#names > 0 and data.times and data.times > 0) and ("  |cff40ff40x%d|r"):format(data.times) or ""
  row.known:SetText((#names > 0 and table.concat(names, ", ") or "|cff606060-|r") .. craft)
  local learn
  if #st.known > 0 then
    learn = data.owners and ("|cff9d9d9dextra recipe item: " .. data.owners .. "|r") or ""
  elseif #st.canLearn > 0 then
    local t = {}
    for _, k in ipairs(st.canLearn) do t[#t + 1] = ns.TooltipCharName(k) end
    learn = "|cff40ff40Can learn:|r " .. table.concat(t, ", ") .. (r[4] == 0 and " |cff9d9d9d(trainer)|r" or data.owners and (" |cff9fc7ff(item on " .. data.owners .. ")|r") or "")
  elseif #st.tooLow > 0 then
    local best = st.tooLow[1]
    for _, t in ipairs(st.tooLow) do if t.rank > best.rank then best = t end end
    learn = ("|cffffa040Needs %d|r (%s has %d)"):format(r[2], ns.TooltipCharName(best.key), best.rank)
  else
    learn = "|cff808080No character with this profession|r"
  end
  if #st.known == 0 and r[4] > 0 and not data.owners and #st.canLearn > 0 then learn = learn .. " |cff9d9d9d(need the recipe item)|r" end
  row.learn:SetText(learn)
end

local function DefaultRecipeSkill()
  local best, bestRank
  for _, key in ipairs(ns.SortedChars(true)) do
    for skill, rank in pairs(ns.db.chars[key].profs or {}) do
      if #ns.RecipesForSkill(skill) > 0 and (not bestRank or (key == ns.meKey and rank > 0) or rank > bestRank) then best, bestRank = skill, rank end
    end
    if key == ns.meKey and best then return best end
  end
  return best or 197
end

local function BuildRecipes(p)
  local search = CreateFrame("EditBox", nil, p, "SearchBoxTemplate")
  search:SetSize(190, 20)
  search:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -33)
  search:HookScript("OnTextChanged", function(self)
    recipeState.search = self:GetText() or ""
    UI.Refresh()
  end)

  local prof = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
  prof:SetWidth(170)
  prof:SetPoint("LEFT", search, "RIGHT", 10, 0)
  prof:SetupMenu(function(_, root)
    local function IsSel(v) return recipeState.skill == v end
    local function SetSel(v) recipeState.skill = v; UI.Refresh() end
    local yours, others = {}, {}
    for _, pr in ipairs(ns.ReagentProfessions()) do
      if #ns.RecipesForSkill(pr.skill) > 0 then
        if #ns.CharsWithSkill(pr.skill) > 0 then yours[#yours + 1] = pr else others[#others + 1] = pr end
      end
    end
    if #yours > 0 then root:CreateTitle("Your professions") end
    for _, pr in ipairs(yours) do root:CreateRadio(pr.name, IsSel, SetSel, pr.skill) end
    if #others > 0 then root:CreateDivider(); root:CreateTitle("Others") end
    for _, pr in ipairs(others) do root:CreateRadio(pr.name, IsSel, SetSel, pr.skill) end
  end)
  p.prof = prof

  local show = CreateFrame("DropdownButton", nil, p, "WowStyle1DropdownTemplate")
  show:SetWidth(190)
  show:SetPoint("LEFT", prof, "RIGHT", 10, 0)
  show:SetupMenu(function(_, root)
    local function IsSel(v) return recipeState.show == v end
    local function SetSel(v) recipeState.show = v; UI.Refresh() end
    root:CreateRadio("All recipes", IsSel, SetSel, "all")
    root:CreateRadio("Known by someone", IsSel, SetSel, "known")
    root:CreateRadio("Not known yet", IsSel, SetSel, "missing")
    root:CreateRadio("Learnable now", IsSel, SetSel, "learnable")
    root:CreateRadio("Recipe items you own", IsSel, SetSel, "owned")
    root:CreateRadio("Craftable from your materials", IsSel, SetSel, "craft")
  end)
  p.show = show

  local note = Text(p, "GameFontDisableSmall", "RIGHT")
  note:SetPoint("RIGHT", f, "RIGHT", -20, 0)
  note:SetPoint("TOP", search, "TOP", 0, -4)
  note:SetText("Open a profession window once per character to record its recipes.")

  local hdr = CreateFrame("Frame", nil, p)
  hdr:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -4)
  hdr:SetSize(LIST_W, 20)
  HeaderLabel(hdr, "Recipe", RC.name + 24)
  HeaderLabel(hdr, "Skill", RC.skill, 40, "CENTER")
  HeaderLabel(hdr, "Known by", RC.known)
  HeaderLabel(hdr, "Learn", RC.learn)

  p.list = CreateList(p, InitRecipeRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -27)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)
  p.empty = Text(p, "GameFontDisable", "CENTER")
  p.empty:SetPoint("CENTER", f.Inset, "CENTER", 0, 0)
end

local function RefreshRecipes(p)
  recipeState.skill = recipeState.skill or DefaultRecipeSkill()
  local agg = ns.Aggregate()
  UI.recipeAgg = agg
  local q = recipeState.search:lower()
  local rows, nKnown, nLearn, nAll = {}, 0, 0, 0
  for _, spell in ipairs(ns.RecipesForSkill(recipeState.skill)) do
    local r = ns.Recipe(spell)
    local st = ns.RecipeStatus(spell)
    local owners = r[4] > 0 and OwnersText(agg, r[4]) or nil
    -- how many times the materials you own (all characters) cover this recipe
    local times = nil
    if #r[6] > 0 then
      times = math.huge
      for i = 1, #r[6], 2 do
        local have = agg[r[6][i]] and agg[r[6][i]].total or 0
        times = math.min(times, math.floor(have / r[6][i + 1]))
      end
    end
    nAll = nAll + 1
    if #st.known > 0 then nKnown = nKnown + 1 elseif #st.canLearn > 0 then nLearn = nLearn + 1 end
    local ok = q == "" or ns.RecipeName(spell):lower():find(q, 1, true) ~= nil
    local show = recipeState.show
    if ok and show == "known" then ok = #st.known > 0
    elseif ok and show == "missing" then ok = #st.known == 0
    elseif ok and show == "learnable" then ok = #st.known == 0 and #st.canLearn > 0
    elseif ok and show == "owned" then ok = owners ~= nil
    elseif ok and show == "craft" then ok = #st.known > 0 and (times or 0) > 0 end
    if ok then rows[#rows + 1] = { spell = spell, status = st, owners = owners, min = r[2], name = ns.RecipeName(spell), times = times } end
  end
  table.sort(rows, function(a, b)
    if a.min ~= b.min then return a.min < b.min end
    return a.name < b.name
  end)
  for i, r in ipairs(rows) do r.index = i end
  SetListData(p.list, rows)
  p.prof:GenerateMenu()
  p.show:GenerateMenu()
  p.empty:SetText(#rows == 0 and "No recipes match." or "")
  local profName = ns.SKILL_NAMES[recipeState.skill] or "?"
  f.status:SetText(("%s: %d of %d recipes known by your characters  ·  %d more learnable now  ·  hover a recipe for its reagents and who can learn it"):format(profName, nKnown, nAll, nLearn))
end

---------------------------------------------------------------------------
-- Bags tab: free bag / bank slots per character and where spare bags should go
---------------------------------------------------------------------------
local SP = { name = 6, bags = 215, equip = 305, bank = 450, tabs = 545, advice = 595 }
local BAG_ICON = 20

local function FreeOf(space)
  if not space then return "|cff505050?|r" end
  local col = space.free < 5 and "|cffff5050" or space.free < 15 and "|cffffa040" or "|cffffffff"
  return ("%s%d|r |cff9d9d9d/ %d|r"):format(col, space.free, space.total)
end

local function BagIconOnEnter(b)
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  if b.bagID then
    GameTooltip:SetItemByID(b.bagID)
  else
    GameTooltip:SetText(b.slot == 5 and "Reagent bag slot" or ("Bag slot " .. b.slot))
    GameTooltip:AddLine("Empty", 1, 0.4, 0.4)
  end
  GameTooltip:Show()
end

local function InitSpaceRow(row, data)
  if not row.built then
    row.built = true
    SetupRowBase(row)
    row.name = Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", SP.name, 0)
    row.name:SetWidth(SP.bags - SP.name - 8)
    row.bags = Text(row, "GameFontHighlightSmall", "CENTER")
    row.bags:SetPoint("LEFT", SP.bags, 0); row.bags:SetWidth(80)
    row.bank = Text(row, "GameFontHighlightSmall", "CENTER")
    row.bank:SetPoint("LEFT", SP.bank, 0); row.bank:SetWidth(90)
    row.tabs = Text(row, "GameFontHighlightSmall", "CENTER")
    row.tabs:SetPoint("LEFT", SP.tabs, 0); row.tabs:SetWidth(40)
    row.advice = Text(row, "GameFontHighlightSmall")
    row.advice:SetPoint("LEFT", SP.advice, 0); row.advice:SetPoint("RIGHT", -6, 0)
    row.icons = {}
    for i = 1, 5 do
      local b = CreateFrame("Button", nil, row)
      b:SetSize(BAG_ICON, BAG_ICON)
      b:SetPoint("LEFT", SP.equip + (i - 1) * (BAG_ICON + 8) + (i == 5 and 6 or 0), 0)
      b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints()
      b.size = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
      b.size:SetPoint("BOTTOMRIGHT", 3, -2)
      b.slot = i
      b:SetScript("OnEnter", BagIconOnEnter)
      b:SetScript("OnLeave", GameTooltip_Hide)
      row.icons[i] = b
    end
    row.text = Text(row, "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", 30, 0); row.text:SetPoint("RIGHT", -6, 0)
    row.bigIcon = row:CreateTexture(nil, "ARTWORK")
    row.bigIcon:SetSize(18, 18); row.bigIcon:SetPoint("LEFT", 6, 0)
    row.title = Text(row, "GameFontNormal")
    row.title:SetPoint("LEFT", 6, 0)
  end
  row.data = data
  local kind = data.kind
  local isChar = kind == "char"
  row.stripe:SetShown(isChar and data.index % 2 == 0)
  for _, fs in ipairs({ row.name, row.bags, row.bank, row.tabs, row.advice }) do fs:SetShown(isChar) end
  for _, b in ipairs(row.icons) do b:SetShown(isChar) end
  row.text:SetShown(kind == "move" or kind == "empty")
  row.bigIcon:SetShown(kind == "move" or kind == "empty")
  row.title:SetShown(kind == "head")

  if isChar then
    local c = ns.db.chars[data.key]
    row.name:SetText(FullName(data.key, true) .. (ns.IsStorageChar(data.key) and " |cff9d9d9d(banker)|r" or ""))
    row.bags:SetText(FreeOf(c.bagSpace))
    row.bank:SetText(FreeOf(c.bankSpace))
    row.tabs:SetText(c.bankTabs and tostring(c.bankTabs) or "|cff505050?|r")
    row.advice:SetText(data.advice or "")
    for i, b in ipairs(row.icons) do
      local sl = c.bagSlots and c.bagSlots[i]
      b.bagID = sl and sl.id
      if not c.bagSlots then
        b.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); b.icon:SetDesaturated(true); b.size:SetText("")
      elseif sl and sl.id then
        b.icon:SetTexture(ns.ItemIcon(sl.id)); b.icon:SetDesaturated(false); b.size:SetText(sl.size)
      else
        b.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"); b.icon:SetDesaturated(false)
        b.size:SetText(i < 5 and "|cffff5050!|r" or "")
      end
    end
  elseif kind == "head" then
    row.title:SetText(data.text)
  elseif kind == "move" then
    local m = data.move
    row.bigIcon:SetTexture(ns.ItemIcon(m.bag))
    local name, q = ns.ItemName(m.bag)
    local where
    if m.freed then
      where = m.from == m.to and "the bag freed above" or ("the bag freed above on %s: mail it"):format(ns.TooltipCharName(m.from))
    elseif m.from == m.to then
      where = m.bucket == "bank" and "take it out of the bank" or m.bucket == "mail" and "it's in the mailbox" or "it's in the bags"
    else
      where = ("it's on %s (%s): mail it"):format(ns.TooltipCharName(m.from), ns.BUCKET_LABEL[m.bucket] or m.bucket)
    end
    local replaces = m.replaces and ("replacing %s (%d)"):format(QualityText(ns.ItemName(m.replaces)), m.oldSize) or "|cff40ff40empty slot|r"
    row.text:SetText(("Equip %s (%d) on %s, bag slot %d, %s  |cff9d9d9d· %s|r  |cff40ff40+%d slots|r"):format(
      QualityText(name, q), m.size, ns.TooltipCharName(m.to), m.slot, replaces, where, m.size - m.oldSize))
  elseif kind == "empty" then
    row.bigIcon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
    row.text:SetText(("%s: bag slot %d is empty and you have no spare bag for it. Craft or buy one%s."):format(
      ns.TooltipCharName(data.key), data.slot, ns.IsStorageChar(data.key) and " (this is a banker: worth it)" or ""))
  end
end

local function BuildSpace(p)
  local intro = Text(p, "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -36)
  intro:SetPoint("RIGHT", f, "RIGHT", -20, 0)
  intro:SetText("Free slots and equipped bags per character. Below: where each spare bag you own should be equipped (bankers first, smallest bag first).")

  local hdr = CreateFrame("Frame", nil, p)
  hdr:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -4)
  hdr:SetSize(LIST_W, 20)
  HeaderLabel(hdr, "Character", SP.name)
  HeaderLabel(hdr, "Bags free", SP.bags, 80, "CENTER")
  HeaderLabel(hdr, "Equipped bags", SP.equip)
  HeaderLabel(hdr, "Bank free", SP.bank, 90, "CENTER")
  HeaderLabel(hdr, "Tabs", SP.tabs, 40, "CENTER")
  HeaderLabel(hdr, "Notes", SP.advice)

  p.list = CreateList(p, InitSpaceRow)
  p.list:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 6, -27)
  p.list:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -24, 6)
end

local function RefreshSpace(p)
  local rows = {}
  local bagFree, bagTotal, bankFree, bankTotal = 0, 0, 0, 0
  for i, key in ipairs(ns.SortedChars(not ns.db.ui.allFactions, false, true)) do
    local c = ns.db.chars[key]
    rows[#rows + 1] = { kind = "char", key = key, index = i, advice = ns.SpaceAdvice(key) }
    if c.bagSpace then bagFree, bagTotal = bagFree + c.bagSpace.free, bagTotal + c.bagSpace.total end
    if c.bankSpace then bankFree, bankTotal = bankFree + c.bankSpace.free, bankTotal + c.bankSpace.total end
  end
  local moves, empty = ns.BagAdvice()
  local gain = 0
  for _, m in ipairs(moves) do gain = gain + m.size - m.oldSize end
  rows[#rows + 1] = { kind = "head", text = " " }
  if #moves > 0 then
    rows[#rows + 1] = { kind = "head", text = ("Bag upgrades  |cff9d9d9d(%d, +%d slots in total)|r"):format(#moves, gain) }
    for _, m in ipairs(moves) do rows[#rows + 1] = { kind = "move", move = m } end
  else
    rows[#rows + 1] = { kind = "head", text = "Bag upgrades  |cff9d9d9d(none: no spare bag is bigger than a bag in use)|r" }
  end
  if #empty > 0 then
    rows[#rows + 1] = { kind = "head", text = "Empty bag slots" }
    for _, e in ipairs(empty) do rows[#rows + 1] = { kind = "empty", key = e.key, slot = e.slot } end
  end
  SetListData(p.list, rows)
  f.status:SetText(("Bags: %d of %d slots free  ·  Bank: %d of %d free  ·  ? = log in on that character once to read its bags, open its bank for bank space"):format(
    bagFree, bagTotal, bankFree, bankTotal))
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local BUILDERS = { BuildOverview, BuildItems, BuildRecipes, BuildHomes, BuildExclude, BuildPlan, BuildMailTab, BuildSell, BuildSpace, BuildChars }
local REFRESHERS = { RefreshOverview, RefreshItems, RefreshRecipes, RefreshHomes, RefreshExclude, RefreshPlan, RefreshMailTab, RefreshSell, RefreshSpace, RefreshChars }

local function SavePosition()
  local point, _, relPoint, x, y = f:GetPoint(1)
  ns.db.ui.point = { point, relPoint, x, y }
end

local function Create()
  f = CreateFrame("Frame", "BankDistroFrame", UIParent, "ButtonFrameTemplate")
  ButtonFrameTemplate_HidePortrait(f)
  f:SetSize(FRAME_W, FRAME_H)
  f:SetScale(ns.db.ui.scale or 1)
  if f.SetTitle then f:SetTitle("BankDistro") else f.TitleText:SetText("BankDistro") end
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition() end)
  local pt = ns.db.ui.point
  if not ns.RestorePoint(f, pt) then f:SetPoint("CENTER") end
  f:Hide()
  tinsert(UISpecialFrames, "BankDistroFrame")
  f:SetScript("OnShow", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN); UI.Refresh() end)
  f:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end)

  f.status = Text(f, "GameFontDisableSmall")
  f.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 8)
  f.status:SetPoint("RIGHT", f, "RIGHT", -14, 0)

  f.Tabs = {}
  for i, name in ipairs(TABS) do
    local tab = CreateFrame("Button", "BankDistroFrameTab" .. i, f, "PanelTabButtonTemplate")
    tab:SetID(i)
    tab:SetText(name)
    if i == 1 then
      tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2)
    else
      tab:SetPoint("TOPLEFT", f.Tabs[i - 1], "TOPRIGHT", 3, 0)
    end
    tab:SetScript("OnClick", function(self)
      PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
      UI.SelectTab(self:GetID())
    end)
    if PanelTemplates_TabResize then PanelTemplates_TabResize(tab, 0) end
    f.Tabs[i] = tab
  end
  PanelTemplates_SetNumTabs(f, #TABS)

  for i, build in ipairs(BUILDERS) do
    local p = CreateFrame("Frame", nil, f)
    p:SetAllPoints()
    p:Hide()
    panels[i] = p
    build(p)
  end

  UI.BuildWelcome()

  local tab = ns.db.ui.tab or 1
  if not BUILDERS[tab] then tab = 1 end
  UI.SelectTab(tab)
end

-- First-run welcome, shown over the panel until dismissed
function UI.BuildWelcome()
  local w = CreateFrame("Frame", nil, f, "BackdropTemplate")
  w:SetPoint("TOPLEFT", f.Inset, "TOPLEFT", 2, -2)
  w:SetPoint("BOTTOMRIGHT", f.Inset, "BOTTOMRIGHT", -2, 2)
  w:SetFrameLevel(f:GetFrameLevel() + 50)
  w:EnableMouse(true)
  local bg = w:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.03, 0.03, 0.05, 0.96)

  local title = w:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
  title:SetPoint("TOP", 0, -50)
  title:SetText("Welcome to BankDistro")
  local sub = w:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  sub:SetPoint("TOP", title, "BOTTOM", 0, -10)
  sub:SetText("See every item on every character, give each banker a job, and send things where they belong.")

  local steps = w:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  steps:SetPoint("TOP", sub, "BOTTOM", 0, -30)
  steps:SetWidth(560)
  steps:SetJustifyH("LEFT")
  steps:SetSpacing(8)
  steps:SetText(table.concat({
    "|cffffd1001.|r Log in on each character once and open its |cffffffffbank|r and a |cffffffffmailbox|r.",
    "     Bank contents can only be read while the bank is open. With Syndicator installed, the rest is filled in for you.",
    "|cffffd1002.|r |cffffffffHomes|r tab: choose a banker for each kind of item, or click |cffffffffApply suggestions|r.",
    "|cffffd1003.|r |cffffffffPlan|r tab: see what has to move. At the bank use |cffffffffTake out to bags|r,",
    "     at the mailbox |cffffffffAttach|r or |cffffffffSend all|r.",
    "|cffffd1004.|r On each banker: take the mail, then |cffffffffDeposit to bank|r.",
    " ",
    "|cff9d9d9dData is saved per account: characters on another Battle.net account don't show up.|r",
  }, "\n"))

  local ok = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
  ok:SetSize(140, 26)
  ok:SetPoint("TOP", steps, "BOTTOM", -76, -30)
  ok:SetText("Let's go")
  ok:SetScript("OnClick", function() ns.db.ui.welcomed = true; w:Hide() end)
  local demo = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
  demo:SetSize(140, 26)
  demo:SetPoint("LEFT", ok, "RIGHT", 12, 0)
  demo:SetText("Show a demo")
  demo:SetScript("OnClick", function() ns.db.ui.welcomed = true; w:Hide(); ns.StartDemo() end)
  f.welcome = w
  w:SetShown(not ns.db.ui.welcomed and not ns.demo)
end

function UI.SelectTab(i)
  if not f then return end
  ns.db.ui.tab = i
  PanelTemplates_SetTab(f, i)
  for j, p in ipairs(panels) do p:SetShown(j == i) end
  UI.Refresh()
end

function UI.Refresh()
  if not f or not f:IsShown() then return end
  local i = ns.db.ui.tab or 1
  REFRESHERS[i](panels[i])
end

-- tab: index or name ("items", "recipes", "homes", "plan", "sell", "chars")
function UI.Show(tab)
  if not ns.me then return end
  if type(tab) == "string" then tab = TAB_INDEX[tab] end
  if not f then Create() end
  f:Show()
  if tab then UI.SelectTab(tab) end
end

function UI.ApplyScale()
  if f then f:SetScale(ns.db.ui.scale or 1) end
end

function UI.Toggle()
  if f and f:IsShown() then f:Hide() else UI.Show() end
end

ns.On("DATA", UI.Refresh)
