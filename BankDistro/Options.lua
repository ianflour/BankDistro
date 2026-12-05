-- BankDistro: Options (Esc » Options » AddOns » BankDistro)
local ADDON, ns = ...

local category

StaticPopupDialogs["BANKDISTRO_RESET_ALL"] = {
  text = "Reset all BankDistro data?\n\nEvery recorded character, home, keep limit and setting is deleted. The UI reloads.",
  button1 = "Reset",
  button2 = CANCEL,
  OnAccept = function()
    BankDistroDB = nil
    ReloadUI()
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  showAlert = true,
}

local function Build()
  local p = CreateFrame("Frame")
  p.name = "BankDistro"

  local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("BankDistro")

  local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
  sub:SetPoint("RIGHT", -16, 0)
  sub:SetJustifyH("LEFT")
  sub:SetText("Type /bd to open the panel. /bd homes, /bd plan and /bd chars jump to a tab.")

  local y = -70
  local function Check(key, label, tip)
    local cb = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 16, y)
    local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    fs:SetText(label)
    local desc = cb:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    desc:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
    desc:SetText(tip)
    cb:SetScript("OnShow", function(self) self:SetChecked(ns.db.ui[key]) end)
    cb:SetScript("OnClick", function(self) ns.db.ui[key] = self:GetChecked() and true or false end)
    y = y - 40
    return cb
  end

  Check("tooltip", "Show counts in item tooltips", "Adds each character's count and the item's home to item tooltips.")
  Check("mailPanel", "Show the Send helper at mailboxes", "Opens next to the mailbox with the items that belong on other characters.")
  Check("bankPanel", "Show the Bank helper at the bank", "Deposit items that live on this character; take out items for others.")
  Check("vendorCheck", "Leave cheap items out of mailing", "Skips items whose auction price isn't worth more than vendor price + 30c postage (needs Auctionator).")
  Check("warnings", "Login warnings", "Mail about to expire, bankers' banks not opened for a week, nearly full banks.")
  Check("mailPopup", "Pop-up when mail is about to expire", "A warning window when a letter on any of your characters expires within 2 days.")
  Check("autoSend", "Send automatically at the mailbox", "Opening a mailbox sends everything at once, without asking: items to their homes, then gold above the reserve. The Stop button stops it.")
  local ig = Check("ignoreGear", "Ignore profession gear and ammo", "Arrows, bullets, fishing poles, profession tools and gear with a profession bonus (e.g. gloves enchanted with +Herbalism) are not counted or mailed.")
  ig:HookScript("OnClick", function()
    if ns.me then ns.ScanBags(); if BankFrame and BankFrame:IsShown() then ns.ScanBank() end end
    ns.Changed()
  end)

  local mm = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
  mm:SetPoint("TOPLEFT", 16, y)
  local mmText = mm:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  mmText:SetPoint("LEFT", mm, "RIGHT", 4, 1)
  mmText:SetText("Show minimap button")
  local mmDesc = mm:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  mmDesc:SetPoint("TOPLEFT", mmText, "BOTTOMLEFT", 0, -2)
  mmDesc:SetText("Drag it around the minimap edge. Also /bd minimap.")
  mm:SetScript("OnShow", function(self) self:SetChecked(not ns.db.ui.minimap.hide) end)
  mm:SetScript("OnClick", function(self)
    ns.db.ui.minimap.hide = not self:GetChecked()
    ns.UpdateMinimapButton()
  end)
  y = y - 40

  -- window size: [-] 100% [+]
  local sizeLabel = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  sizeLabel:SetPoint("TOPLEFT", 20, y - 4)
  sizeLabel:SetText("Window size")
  local value = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  local function Step(delta)
    local v = math.floor(((ns.db.ui.scale or 1) + delta) * 20 + 0.5) / 20
    ns.db.ui.scale = math.max(0.6, math.min(1.4, v))
    value:SetText(math.floor(ns.db.ui.scale * 100 + 0.5) .. "%")
    if ns.UI and ns.UI.ApplyScale then ns.UI.ApplyScale() end
  end
  local minus = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  minus:SetSize(26, 22)
  minus:SetPoint("LEFT", sizeLabel, "RIGHT", 12, 0)
  minus:SetText("-")
  minus:SetScript("OnClick", function() Step(-0.05) end)
  value:SetPoint("LEFT", minus, "RIGHT", 8, 0)
  value:SetWidth(44)
  local plus = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  plus:SetSize(26, 22)
  plus:SetPoint("LEFT", value, "RIGHT", 8, 0)
  plus:SetText("+")
  plus:SetScript("OnClick", function() Step(0.05) end)
  p:HookScript("OnShow", function() Step(0) end)
  y = y - 40

  local import = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  import:SetSize(220, 24)
  import:SetPoint("TOPLEFT", 20, y - 8)
  import:SetText("Re-import from Syndicator")
  import:SetScript("OnClick", function()
    ns.Print(("Imported %d character(s) / guild bank(s) from Syndicator."):format(ns.ImportFromSyndicator(true)))
  end)
  import:SetEnabled(_G.Syndicator ~= nil)

  local note = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  note:SetPoint("LEFT", import, "RIGHT", 10, 0)
  note:SetText("Fills in characters you haven't logged in with BankDistro yet. Your own recordings are newer and win.")

  local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  reset:SetSize(220, 24)
  reset:SetPoint("TOPLEFT", import, "BOTTOMLEFT", 0, -10)
  reset:SetText("Reset window positions")
  reset:SetScript("OnClick", function()
    ns.db.ui.point, ns.db.ui.bankPoint = nil, nil
    if BankDistroFrame then BankDistroFrame:ClearAllPoints(); BankDistroFrame:SetPoint("CENTER") end
  end)

  local wipeBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  wipeBtn:SetSize(220, 24)
  wipeBtn:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -44)
  wipeBtn:SetText("Reset all data...")
  wipeBtn:SetScript("OnClick", function() StaticPopup_Show("BANKDISTRO_RESET_ALL") end)
  local wipeNote = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  wipeNote:SetPoint("LEFT", wipeBtn, "RIGHT", 10, 0)
  wipeNote:SetText("Forgets every character, home, keep limit and setting, then reloads the UI.")

  local demo = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  demo:SetSize(220, 24)
  demo:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -10)
  demo:SetText("Demo mode on / off")
  demo:SetScript("OnClick", function() ns.ToggleDemo() end)
  local demoNote = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  demoNote:SetPoint("LEFT", demo, "RIGHT", 10, 0)
  demoNote:SetText("Made-up characters and items for screenshots. Your own data is untouched. Also /bd demo.")

  if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(p, "BankDistro")
    Settings.RegisterAddOnCategory(category)
  end
end

ns.On("READY", Build)

function ns.OpenOptions()
  if category and Settings.OpenToCategory then
    Settings.OpenToCategory(category:GetID())
  end
end
