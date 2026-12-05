-- BankDistro: export every item as CSV (/bd export), for spreadsheets and planning outside the game
local ADDON, ns = ...

local frame

local function Field(v)
  v = tostring(v or "")
  if v:find('[,"\n]') then v = '"' .. v:gsub('"', '""') .. '"' end
  return v
end

function ns.BuildCSV()
  local chars = ns.SortedChars(false)
  local header = { "ItemID", "Name", "Category", "Home", "Total" }
  for _, key in ipairs(chars) do header[#header + 1] = ns.db.chars[key].name or key end
  local lines = { table.concat(header, ",") }

  local rows = {}
  for id, it in pairs(ns.Aggregate()) do rows[#rows + 1] = it end
  table.sort(rows, function(a, b) return (ns.ItemName(a.id)) < (ns.ItemName(b.id)) end)

  for _, it in ipairs(rows) do
    local name = ns.ItemName(it.id)
    local cat = ns.ItemCategory(it.id)
    local home = ns.GetHome(it.id)
    local fields = {
      it.id, Field(name), Field(cat and ns.CategoryName(cat) or ""),
      Field(home and ns.db.chars[home] and ns.db.chars[home].name or ""), it.total,
    }
    for _, key in ipairs(chars) do
      local cc = it.counts[key]
      fields[#fields + 1] = cc and cc.total or 0
    end
    lines[#lines + 1] = table.concat(fields, ",")
  end
  return table.concat(lines, "\n"), #rows
end

local function Create()
  frame = CreateFrame("Frame", "BankDistroExportFrame", UIParent, "ButtonFrameTemplate")
  ButtonFrameTemplate_HidePortrait(frame)
  frame:SetSize(640, 460)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  if frame.SetTitle then frame:SetTitle("BankDistro export (CSV)") end
  tinsert(UISpecialFrames, "BankDistroExportFrame")

  local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 8, -8)
  scroll:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT", -28, 8)
  local edit = CreateFrame("EditBox", nil, scroll)
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  edit:SetFontObject("ChatFontNormal")
  edit:SetWidth(580)
  edit:SetScript("OnEscapePressed", function() frame:Hide() end)
  scroll:SetScrollChild(edit)
  frame.edit = edit

  frame.hint = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  frame.hint:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 8)
  frame.hint:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
  frame.hint:SetJustifyH("LEFT")
end

function ns.ShowExport()
  if not ns.me then return end
  if not frame then Create() end
  local text, n = ns.BuildCSV()
  frame.edit:SetText(text)
  frame.hint:SetText(("%d items. Press Ctrl+A, then Ctrl+C, and paste into a spreadsheet."):format(n))
  frame:Show()
  frame.edit:SetFocus()
  frame.edit:HighlightText()
end
