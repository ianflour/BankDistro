-- BankDistro: look into any character's bags or bank slot by slot (as last recorded),
-- and /bd find <text> to search every character.
local ADDON, ns = ...

---@class BankDistroSlotButton : Button
---@field id number|nil item in this slot
---@field icon Texture
---@field border Texture
---@field count FontString

local ICON, GAP, COLS = 34, 3, 10
local W = COLS * (ICON + GAP) + 40

local view = { key = nil, where = "bags", search = "" }
local frame

local function Text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

-- "Backpack", "Bag 2", "Bank tab 1", "Reagent bag", guild tab names
local function ContainerName(c, slots, where)
  if c.isGuild then return slots.name and slots.name ~= "" and slots.name or ("Tab " .. slots.bag) end
  local B = Enum.BagIndex
  if where == "bags" then
    if slots.bag == 0 then return "Backpack" end
    if B and slots.bag == B.ReagentBag then return "Reagent bag" end
    return "Bag " .. slots.bag
  end
  local first = B and B.CharacterBankTab_1
  if first and slots.bag >= first then return "Bank tab " .. (slots.bag - first + 1) end
  return "Bank " .. slots.bag
end

local function Matches(id)
  if view.search == "" then return true end
  if tostring(id) == view.search then return true end
  local name = ns.ItemName(id)
  return name:lower():find(view.search, 1, true) ~= nil
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local headers, buttons = {}, {}

local function Button(i)
  local b = buttons[i]
  if b then return b end
  b = CreateFrame("Button", nil, frame.content) --[[@as BankDistroSlotButton]]
  b:SetSize(ICON, ICON)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.border = b:CreateTexture(nil, "OVERLAY")
  b.border:SetAllPoints()
  b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnEnter", function(self)
    if not self.id then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.id)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  b:SetScript("OnClick", function(self, button)
    if not self.id then return end
    if button == "RightButton" then ns.UI.ItemMenu(self, self.id, (ns.ItemName(self.id))) return end
    local link = ns.ItemLink and ns.ItemLink(self.id)
    if link and (IsShiftKeyDown() or IsControlKeyDown()) then HandleModifiedItemClick(link) end
  end)
  buttons[i] = b
  return b
end

local function Header(i)
  local h = headers[i]
  if h then return h end
  h = Text(frame.content, "GameFontNormal")
  headers[i] = h
  return h
end

local function Refresh()
  if not frame or not frame:IsShown() then return end
  local key = view.key
  local c = key and ns.db.chars[key]
  if not c then key = ns.meKey; c = ns.me; view.key = key end
  if frame.SetTitle then frame:SetTitle(ns.db.chars[key].name .. (c.isGuild and "" or (" · " .. (view.where == "bank" and "Bank" or "Bags")))) end
  if frame.dd.GenerateMenu then frame.dd:GenerateMenu() end
  if c.isGuild then view.where = "bank" end
  frame.bagsBtn:SetEnabled(view.where ~= "bags" and not c.isGuild)
  frame.bankBtn:SetEnabled(view.where ~= "bank")

  local containers = c.layout and c.layout[view.where]
  local y, nb, nh, used, total, hits = -4, 0, 0, 0, 0, 0
  for _, slots in ipairs(containers or {}) do
    nh = nh + 1
    local h = Header(nh)
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 2, y)
    local filled = 0
    for s = 1, slots.size do if slots[s] then filled = filled + 1 end end
    h:SetText(("%s  |cff9d9d9d%d/%d|r"):format(ContainerName(c, slots, view.where), filled, slots.size))
    h:Show()
    y = y - 18
    used, total = used + filled, total + slots.size
    for s = 1, slots.size do
      nb = nb + 1
      local b = Button(nb)
      local col, row = (s - 1) % COLS, math.floor((s - 1) / COLS)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 2 + col * (ICON + GAP), y - row * (ICON + GAP))
      local v = slots[s]
      if v then
        local id, count = ns.UnpackSlot(v)
        b.id = id
        b.icon:SetTexture(ns.ItemIcon(id))
        b.count:SetText(count > 1 and count or "")
        local _, q = ns.ItemName(id)
        local qc = q and q >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        b.border:SetShown(qc ~= nil and qc ~= false)
        if qc then b.border:SetVertexColor(qc.r, qc.g, qc.b) end
        local hit = Matches(id)
        if hit and view.search ~= "" then hits = hits + 1 end
        b:SetAlpha(hit and 1 or 0.2)
      else
        b.id = nil
        b.icon:SetTexture(nil)
        b.count:SetText("")
        b.border:Hide()
        b:SetAlpha(view.search == "" and 1 or 0.2)
      end
      b:Show()
    end
    y = y - math.ceil(slots.size / COLS) * (ICON + GAP) - 8
  end
  for i = nb + 1, #buttons do buttons[i]:Hide() end
  for i = nh + 1, #headers do headers[i]:Hide() end
  frame.content:SetHeight(math.max(1, -y))

  local when = view.where == "bank" and c.bankScanned or c.bagsScanned
  local src = view.where == "bank" and c.bankSource or c.bagsSource
  if not containers or not containers[1] then
    frame.empty:SetText(view.where == "bank" and "Bank not recorded slot by slot yet.\nOpen this character's bank once." or
      "Bags not recorded slot by slot yet.\nLog in on this character once.")
    frame.empty:Show()
    frame.status:SetText("")
  else
    frame.empty:Hide()
    local age = when and (math.floor((time() - when) / 3600) .. "h ago") or "?"
    frame.status:SetText(("%d/%d slots used · %s%s"):format(used, total,
      src and "from Syndicator" or ("recorded " .. age), view.search ~= "" and ("  ·  |cffffd100%d match(es)|r"):format(hits) or ""))
  end
end
ns.RefreshViewer = Refresh

local function Create()
  frame = CreateFrame("Frame", "BankDistroViewer", UIParent, "ButtonFrameTemplate")
  ButtonFrameTemplate_HidePortrait(frame)
  frame:SetSize(W, 560)
  frame:SetPoint("CENTER", 260, 0)
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  tinsert(UISpecialFrames, "BankDistroViewer")
  frame:SetScript("OnShow", Refresh)

  local dd = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
  dd:SetWidth(180)
  dd:SetPoint("TOPLEFT", 12, -30)
  dd:SetupMenu(function(_, root)
    for _, key in ipairs(ns.SortedChars(false, false)) do
      root:CreateRadio(ns.UI.FullName(key, true), function(k) return view.key == k end,
        function(k) view.key = k; if not ns.db.chars[k].isGuild and view.where ~= "bags" and view.where ~= "bank" then view.where = "bags" end; Refresh() end, key)
    end
  end)
  frame.dd = dd

  local function Toggle(text, where)
    local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    b:SetSize(56, 22)
    b:SetText(text)
    b:SetScript("OnClick", function() view.where = where; Refresh() end)
    return b
  end
  frame.bagsBtn = Toggle("Bags", "bags")
  frame.bagsBtn:SetPoint("LEFT", dd, "RIGHT", 6, 0)
  frame.bankBtn = Toggle("Bank", "bank")
  frame.bankBtn:SetPoint("LEFT", frame.bagsBtn, "RIGHT", 2, 0)

  local search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
  search:SetSize(110, 20)
  search:SetPoint("LEFT", frame.bankBtn, "RIGHT", 10, 0)
  search:HookScript("OnTextChanged", function(self)
    view.search = (self:GetText() or ""):lower()
    Refresh()
  end)
  frame.search = search

  local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 6, -6)
  scroll:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -26, 6)
  frame.content = CreateFrame("Frame", nil, scroll)
  frame.content:SetSize(COLS * (ICON + GAP), 1)
  scroll:SetScrollChild(frame.content)

  frame.empty = Text(frame, "GameFontDisable", "CENTER")
  frame.empty:SetPoint("CENTER", frame.Inset, "CENTER")
  frame.status = Text(frame, "GameFontDisableSmall")
  frame.status:SetPoint("BOTTOMLEFT", 12, 8)
  frame.status:SetPoint("RIGHT", -12, 0)

  ns.On("DATA", Refresh)
end

-- Open the viewer on a character (key), "bags" or "bank"
function ns.OpenViewer(key, where)
  if not ns.me then return end
  if not frame then Create() end
  view.key = key or view.key or ns.meKey
  local c = ns.db.chars[view.key]
  view.where = (c and c.isGuild) and "bank" or where or view.where or "bags"
  frame:Show()
  Refresh()
end

-- "/bd view anna bank": a character by (part of) its name
function ns.FindCharByText(text)
  text = (text or ""):lower()
  if text == "" then return ns.meKey end
  local exact = ns.FindCharByMailName(text)
  if exact then return exact end
  for _, key in ipairs(ns.SortedChars(false, true)) do
    local name = (ns.db.chars[key].name or ""):lower()
    if name:find(text, 1, true) then return key end
  end
end

---------------------------------------------------------------------------
-- /bd find <text>: every character's count of matching items, in chat
---------------------------------------------------------------------------
-- Returns { { id, name, quality, total, where = { {key, bags, bank, mail} } } }, sorted by name
function ns.FindItems(text)
  text = (text or ""):lower()
  local found = {}
  if text == "" then return found end
  local asID = tonumber(text)
  for id, it in pairs(ns.Aggregate()) do
    local name, q = ns.ItemName(id)
    if id == asID or name:lower():find(text, 1, true) then
      local where = {}
      for key, cc in pairs(it.counts) do
        if cc.total > 0 then where[#where + 1] = { key = key, bags = cc.bags, bank = cc.bank, mail = cc.mail, total = cc.total } end
      end
      table.sort(where, function(a, b) return a.total > b.total end)
      found[#found + 1] = { id = id, name = name, quality = q, total = it.total, where = where }
    end
  end
  table.sort(found, function(a, b) return a.name < b.name end)
  return found
end

function ns.PrintFind(text)
  local found = ns.FindItems(text)
  if #found == 0 then ns.Print(("Nothing matches \"%s\"."):format(text or "")) return end
  for i, f in ipairs(found) do
    if i > 10 then ns.Print(("... and %d more. Narrow it down, or search in /bd items."):format(#found - 10)) break end
    local parts = {}
    for j, w in ipairs(f.where) do
      if j > 5 then parts[#parts + 1] = "..." break end
      local bits = {}
      if w.bags > 0 then bits[#bits + 1] = "bags " .. w.bags end
      if w.bank > 0 then bits[#bits + 1] = "bank " .. w.bank end
      if w.mail > 0 then bits[#bits + 1] = "mail " .. w.mail end
      parts[#parts + 1] = ns.TooltipCharName(w.key) .. " " .. table.concat(bits, "/")
    end
    local link = ns.ItemLink and ns.ItemLink(f.id) or f.name
    ns.Print(("%s x%d: %s"):format(link, f.total, table.concat(parts, ", ")))
  end
end
