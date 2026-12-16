-- BankDistro: mailbox & bank helpers
local ADDON, ns = ...

local ROW_H = 20
local MAX_SEND = ATTACHMENTS_MAX_SEND or 12

local function Text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

local function SidePanel(name, title, w, h)
  local p = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
  ButtonFrameTemplate_HidePortrait(p)
  p:SetSize(w, h)
  if p.SetTitle then p:SetTitle(title) else p.TitleText:SetText(title) end
  p:SetToplevel(true)
  p:EnableMouse(true)
  p:Hide()
  return p
end

local function Throttled(fn)
  local pending = false
  return function()
    if pending then return end
    pending = true
    C_Timer.After(0.1, function() pending = false; fn() end)
  end
end

---------------------------------------------------------------------------
-- Mailbox helper
---------------------------------------------------------------------------
local mail

local function FreeAttachmentSlots()
  local free = 0
  for i = 1, MAX_SEND do
    if not select(2, GetSendMailItem(i)) then free = free + 1 end
  end
  return free
end

-- onlyID: attach just that item's stacks (clicking an item row); nil: everything for key
local function AttachFor(key, onlyID)
  if InCombatLockdown() then return end
  local c = ns.db.chars[key]
  if not c then return end
  local free = FreeAttachmentSlots()
  local current = SendMailNameEditBox and SendMailNameEditBox:GetText() or ""
  if free < MAX_SEND and ns.FindCharByMailName(current) ~= key then
    ns.Print("This mail already has items for someone else. Send it or take them out first.")
    return
  end

  if SetSendMailShowing then SetSendMailShowing(true) elseif MailFrameTab2 then MailFrameTab2:Click() end
  -- Never use container items unless the send tab is really showing (otherwise items would be *used*).
  if not (SendMailFrame and SendMailFrame:IsShown()) then return end

  SendMailNameEditBox:SetText(ns.MailName(c))
  if SendMailSubjectEditBox and (SendMailSubjectEditBox:GetText() or "") == "" then
    SendMailSubjectEditBox:SetText("BankDistro")
  end

  local stacks = {}
  for _, s in ipairs(ns.OutgoingSlots(ns.PLAYER_BAGS)[key] or {}) do
    if not onlyID or s.id == onlyID then stacks[#stacks + 1] = s end
  end
  table.sort(stacks, function(a, b) if a.id ~= b.id then return a.id < b.id end return a.count > b.count end)
  local n = 0
  for _, s in ipairs(stacks) do
    if n >= free then break end
    C_Container.UseContainerItem(s.bag, s.slot)
    n = n + 1
  end
  local left = #stacks - n
  mail.status:SetText(("Attached %d stack(s) for %s. Click |cffffd100Send|r.%s"):format(n, c.name,
    left > 0 and ("  %d more after this one."):format(left) or ""))
end

-- Fill in a gold mail: everything above the reserve to the gold character. Returns true when ready to send.
local function AttachGold()
  if InCombatLockdown() then return false end
  local key, amount = ns.GoldToSend()
  if not key then return false end
  if MAX_SEND - FreeAttachmentSlots() > 0 then
    ns.Print("Send or clear the mail you're writing first.")
    return false
  end
  if SetSendMailShowing then SetSendMailShowing(true) elseif MailFrameTab2 then MailFrameTab2:Click() end
  if not (SendMailFrame and SendMailFrame:IsShown()) then return false end
  SendMailNameEditBox:SetText(ns.MailName(ns.db.chars[key]))
  if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText("Gold") end
  if SendMailSendMoneyButton and SendMailSendMoneyButton.Click then SendMailSendMoneyButton:Click() end -- "Send money", not COD
  -- Blizzard's money boxes are what its Send button reads
  if SendMailMoney and MoneyInputFrame_SetCopper then MoneyInputFrame_SetCopper(SendMailMoney, amount) end
  SetSendMailMoney(amount)
  mail.status:SetText(("%s for %s filled in. Click |cffffd100Send|r."):format(GetMoneyString(amount, true), ns.db.chars[key].name))
  return true
end

---------------------------------------------------------------------------
-- Send-all chain: attach up to 12 stacks -> send -> next batch, until nothing is left; then the gold
---------------------------------------------------------------------------
local chain
local chainFrame = CreateFrame("Frame")
local MAX_CHAIN_MAILS = 60

local sendAllBlocked -- set when the game refuses automatic sending; Send all stays off this session

local CHAIN_EVENTS = { "MAIL_SEND_SUCCESS", "MAIL_FAILED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }

local function StopChain(msg)
  chain = nil
  chainFrame:SetScript("OnUpdate", nil)
  chainFrame:UnregisterAllEvents()
  if mail then
    if msg then mail.status:SetText(msg) end
    mail.sendAll:SetText("Send all")
  end
end

local function Outgoing()
  local out = ns.OutgoingSlots(ns.PLAYER_BAGS)
  local keys = {}
  for key in pairs(out) do keys[#keys + 1] = key end
  table.sort(keys)
  return keys, out
end

local ChainStep

-- Wait until the attachments stop changing, then send.
local function WaitThenSend(_, elapsed)
  if not chain then return end
  chain.wait = chain.wait + elapsed
  if not (MailFrame and MailFrame:IsShown()) then StopChain("Stopped: mailbox closed.") return end
  local attached = MAX_SEND - FreeAttachmentSlots()
  if chain.gold then attached = attached + ((GetSendMailMoney and GetSendMailMoney() or 0) > 0 and 1 or 0) end
  if attached ~= chain.lastAttached then
    chain.lastAttached, chain.stable = attached, 0
  else
    chain.stable = chain.stable + elapsed
  end
  if attached > 0 and chain.stable > 0.4 then
    chainFrame:SetScript("OnUpdate", nil)
    if GetMoney() < (GetSendMailPrice() or 0) then StopChain("Stopped: not enough gold for postage.") return end
    chain.awaiting = true
    local subject = SendMailSubjectEditBox and SendMailSubjectEditBox:GetText() or ""
    SendMail(SendMailNameEditBox:GetText(), subject ~= "" and subject or "BankDistro", "")
  elseif chain.wait > 4 then
    StopChain("Stopped: items didn't attach.")
  end
end

function ChainStep()
  if not chain then return end
  if InCombatLockdown() then StopChain("Stopped: in combat.") return end
  if chain.sent >= MAX_CHAIN_MAILS then StopChain("Stopped after " .. chain.sent .. " mails.") return end
  local keys = Outgoing()
  chain.gold = false
  if not keys[1] then
    if not chain.goldDone and ns.GoldToSend() then
      chain.goldDone = true
      if AttachGold() then
        chain.gold = true
        chain.wait, chain.stable, chain.lastAttached = 0, 0, -1
        chainFrame:SetScript("OnUpdate", WaitThenSend)
        return
      end
    end
    local msg = ("|cff40ff40Done.|r %d mail(s) sent."):format(chain.sent)
    if chain.auto and chain.sent > 0 then ns.Print("Sent " .. chain.sent .. " mail(s) automatically.") end
    StopChain(msg)
    return
  end
  AttachFor(keys[1])
  chain.wait, chain.stable, chain.lastAttached = 0, 0, -1
  chainFrame:SetScript("OnUpdate", WaitThenSend)
end

StaticPopupDialogs["BANKDISTRO_SEND_ALL"] = {
  text = "%s",
  button1 = "Send all",
  button2 = CANCEL,
  OnAccept = function() ns.StartSendAll(false) end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

-- auto: started by "Send automatically at the mailbox" (no confirmation)
function ns.StartSendAll(auto)
  if chain or not mail then return end
  chain = { sent = 0, auto = auto }
  for _, e in ipairs(CHAIN_EVENTS) do chainFrame:RegisterEvent(e) end
  mail.sendAll:SetText("Stop")
  ChainStep()
end

local function ConfirmSendAll()
  if InCombatLockdown() then return end
  if MAX_SEND - FreeAttachmentSlots() > 0 then
    ns.Print("Send or clear the mail you're writing first.")
    return
  end
  local keys, out = Outgoing()
  local stacks, mails, names = 0, 0, {}
  for _, key in ipairs(keys) do
    stacks = stacks + #out[key]
    mails = mails + math.ceil(#out[key] / MAX_SEND)
    names[#names + 1] = ns.db.chars[key].name
  end
  local goldKey, gold = ns.GoldToSend()
  if stacks == 0 and not goldKey then return end
  local text = stacks > 0 and ("Send %d stack(s) in %d mail(s) to %s?\n\nPostage about %s."):format(
    stacks, mails, table.concat(names, ", "), GetMoneyString(stacks * ns.POSTAGE, true)) or "Send gold?"
  if goldKey then
    text = text .. ("\n\nThen %s to %s (keeping %s)."):format(GetMoneyString(gold, true), ns.db.chars[goldKey].name,
      GetMoneyString(ns.db.ui.goldReserve or 0, true))
  end
  StaticPopup_Show("BANKDISTRO_SEND_ALL", text)
end

chainFrame:SetScript("OnEvent", function(_, e, addon)
  if not chain then return end
  if e == "MAIL_SEND_SUCCESS" and chain.awaiting then
    chain.awaiting = false
    chain.sent = chain.sent + 1
    mail.status:SetText(("Sent %d mail(s)..."):format(chain.sent))
    C_Timer.After(0.7, ChainStep)
  elseif e == "MAIL_FAILED" then
    StopChain("Stopped: the mail failed to send.")
  elseif (e == "ADDON_ACTION_BLOCKED" or e == "ADDON_ACTION_FORBIDDEN") and addon == ADDON then
    sendAllBlocked = true
    StopChain("The game blocked automatic sending: use Attach + Send.")
    mail.sendAll:SetEnabled(false)
  end
end)

local function InitMailRow(row, data)
  if not row.built then
    row.built = true
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 16, 0)
    row.label = Text(row, "GameFontHighlightSmall")
    row.label:SetWordWrap(false)
    row.count = Text(row, "GameFontHighlightSmall", "RIGHT")
    row.count:SetPoint("RIGHT", -8, 0)
    row.btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.btn:SetSize(74, 20)
    row.btn:SetPoint("RIGHT", -2, 0)
    row.btn:SetText("Attach")
    row.btn:SetScript("OnClick", function(self) AttachFor(self:GetParent().data.key) end)
    row:SetScript("OnEnter", function(self)
      if self.data.kind == "item" then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.data.id)
        GameTooltip:AddLine("Click: attach this item for " .. (ns.db.chars[self.data.key] and ns.MailName(ns.db.chars[self.data.key]) or self.data.key) .. ".", 0.25, 1, 0.25, true)
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self)
      if self.data.kind == "item" then AttachFor(self.data.key, self.data.id) end
    end)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  end
  row.data = data
  row.label:ClearAllPoints()
  if data.kind == "target" then
    row.icon:Hide()
    row.count:Hide()
    row.btn:Show()
    row.label:SetFontObject("GameFontNormal")
    row.label:SetPoint("LEFT", 4, 0)
    row.label:SetPoint("RIGHT", row.btn, "LEFT", -4, 0)
    row.label:SetText(ns.TooltipCharName(data.key) .. ("  |cff9d9d9d%d stacks|r"):format(data.stacks))
  else
    row.icon:Show()
    row.count:Show()
    row.btn:Hide()
    row.icon:SetTexture(ns.ItemIcon(data.id))
    row.label:SetFontObject("GameFontHighlightSmall")
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.label:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    local name, q = ns.ItemName(data.id)
    row.label:SetText(ns.UI.QualityText(name, q))
    row.count:SetText("x" .. data.count)
  end
end

-- Bank items that belong on other characters: { { id, count, home }, ... } sorted by name
local function BankStacksForOthers()
  local list = {}
  local me = ns.me
  if me.ignoreSource then return list end
  for id, count in pairs(me.bank) do
    local home = ns.GetHome(id)
    local hc = home and ns.db.chars[home]
    if hc and home ~= ns.meKey and hc.faction == me.faction and not ns.IsBound(me, id, "bank")
      and not ns.SkipMail(id, math.min(count, 20)) then
      list[#list + 1] = { id = id, count = count, home = home }
    end
  end
  table.sort(list, function(a, b) return (ns.ItemName(a.id)) < (ns.ItemName(b.id)) end)
  return list
end

local function RefreshMail()
  if not mail or not mail:IsShown() then return end
  local out = ns.OutgoingSlots(ns.PLAYER_BAGS)
  local rows, keys = {}, {}
  for key in pairs(out) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local stacks = out[key]
    rows[#rows + 1] = { kind = "target", key = key, stacks = #stacks }
    local byItem, order = {}, {}
    for _, s in ipairs(stacks) do
      if not byItem[s.id] then byItem[s.id] = 0; order[#order + 1] = s.id end
      byItem[s.id] = byItem[s.id] + s.count
    end
    table.sort(order, function(a, b) return (ns.ItemName(a)) < (ns.ItemName(b)) end)
    for _, id in ipairs(order) do rows[#rows + 1] = { kind = "item", id = id, count = byItem[id], key = key } end
  end
  mail.list:SetDataProvider(CreateDataProvider(rows), ScrollBoxConstants.RetainScrollPosition)

  if ns.me.ignoreSource then
    mail.empty:SetText("This character keeps what it carries\n(\"Sends items\" is off in Characters).")
  else
    mail.empty:SetText("|cff40ff40Nothing to send.|r\nEverything in your bags is home\nor has no home set.")
  end
  mail.empty:SetShown(#rows == 0)
  local goldKey, gold = ns.GoldToSend()
  if not chain then mail.sendAll:SetEnabled((#rows > 0 or goldKey ~= nil) and not sendAllBlocked) end
  mail.gold:SetShown(goldKey ~= nil)
  mail.goldNote:SetText(goldKey and ("Gold: %s » %s"):format(GetMoneyString(gold, true), ns.TooltipCharName(goldKey)) or "")

  local inBank = BankStacksForOthers()
  mail.bankItems = inBank
  local text = ""
  if #inBank > 0 then
    local names = {}
    for i = 1, math.min(2, #inBank) do names[i] = (ns.ItemName(inBank[i].id)) end
    text = "|cffffa040Still in your bank:|r " .. table.concat(names, ", ")
      .. (#inBank > 2 and (" |cff9d9d9d+%d more (hover)|r"):format(#inBank - 2) or "")
  end
  mail.bankNote:SetText(text)
  mail.bankHover:SetShown(#inBank > 0)
  local price = GetSendMailPrice and GetSendMailPrice() or 0
  local attached = MAX_SEND - FreeAttachmentSlots()
  mail.postage:SetText(attached > 0 and ("Attached %d/%d · postage %s"):format(attached, MAX_SEND, GetMoneyString(price, true)) or "")

  local n, soonest = ns.CountExpiringHere(ns.MAIL_REMIND_DAYS)
  mail.expire:SetShown(n > 0)
  if n > 0 then
    local l = ns.SoonestInboxLetter(ns.MAIL_REMIND_DAYS)
    mail.expire:SetText(l and ns.CanReturnLetter(l) and "Return" or "Take")
    mail.expireNote:SetText(("|cffff6060%d letter(s) expire soon|r (first in %s)"):format(n,
      ns.FormatTimeLeft(math.floor(soonest * 86400))))
  else
    mail.expireNote:SetText("")
  end
end
local RefreshMailSoon = Throttled(RefreshMail)

---------------------------------------------------------------------------
-- Collect: take letters matching a filter, one at a time, until none is left
---------------------------------------------------------------------------
local collect
local collector = CreateFrame("Frame")

local function StopCollect(msg)
  collect = nil
  collector:SetScript("OnUpdate", nil)
  collector:UnregisterAllEvents()
  if mail then
    mail.collect:SetText("Collect")
    if msg then mail.status:SetText(msg) end
  end
end

local function CollectStep(_, elapsed)
  local c = collect
  if not c then return end
  c.wait = c.wait + elapsed
  if c.wait < (c.waiting and 2 or 0.35) then return end -- the inbox update ends the wait early
  c.wait, c.waiting = 0, false
  if not (MailFrame and MailFrame:IsShown()) then StopCollect("Stopped: mailbox closed.") return end
  if InCombatLockdown() then StopCollect("Stopped: in combat.") return end
  if c.taken >= 100 then StopCollect(("Stopped after %d letters."):format(c.taken)) return end
  for i = 1, GetInboxNumItems() do
    if ns.InboxMatches(i, c.filter) then
      local _, _, sender, subject, money, _, daysLeft, hasItem = GetInboxHeaderInfo(i)
      local sig = tostring(sender) .. "|" .. tostring(subject) .. "|" .. tostring(daysLeft) .. "|" .. tostring(money)
      c.tries[sig] = (c.tries[sig] or 0) + 1
      if c.tries[sig] <= 3 then -- a letter that won't empty (unique item...) is skipped
        if c.filter == "gold" then
          TakeInboxMoney(i)
        else
          if hasItem and #ns.EmptySlots(ns.GENERAL_BAGS) == 0 then StopCollect("Stopped: your bags are full.") return end
          if AutoLootMailItem then AutoLootMailItem(i) else
            if (money or 0) > 0 then TakeInboxMoney(i) end
            if hasItem then TakeInboxItem(i, 1) end
          end
        end
        c.taken = c.taken + 1
        c.waiting = true
        mail.status:SetText(("Collecting... %d"):format(c.taken))
        return
      end
    end
  end
  StopCollect(c.taken > 0 and ("|cff40ff40Done.|r Collected from %d letter(s)."):format(c.taken) or "Nothing matches.")
end

collector:SetScript("OnEvent", function()
  if collect then collect.waiting = false end
end)

function ns.StartCollect()
  if collect then StopCollect("Stopped.") return end
  if InCombatLockdown() or not mail then return end
  collect = { filter = ns.db.ui.collectFilter or "mine", taken = 0, wait = 1, waiting = false, tries = {} }
  collector:RegisterEvent("MAIL_INBOX_UPDATE")
  collector:SetScript("OnUpdate", CollectStep)
  mail.collect:SetText("Stop")
end

local function CreateMail()
  mail = SidePanel("BankDistroMailPanel", "BankDistro · Send", 300, 500)
  mail:SetScript("OnShow", RefreshMail)

  local intro = Text(mail, "GameFontHighlightSmall")
  intro:SetPoint("TOPLEFT", 14, -32)
  intro:SetPoint("RIGHT", -14, 0)
  intro:SetText("Bag items whose home is another character.\nAttach fills up to 12 stacks, then press Send.")

  local box = CreateFrame("Frame", nil, mail, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, mail, "MinimalScrollBar")
  box:SetPoint("TOPLEFT", mail.Inset, "TOPLEFT", 4, -4)
  box:SetPoint("BOTTOMRIGHT", mail.Inset, "BOTTOMRIGHT", -20, 4)
  bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, 0)
  bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ROW_H + 2)
  view:SetElementInitializer("Button", InitMailRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
  mail.list = box

  mail.empty = Text(mail, "GameFontDisable", "CENTER")
  mail.empty:SetPoint("CENTER", mail.Inset, "CENTER")

  mail.bankNote = Text(mail, "GameFontHighlightSmall")
  mail.bankNote:SetPoint("BOTTOMLEFT", mail.Inset, "BOTTOMLEFT", 6, 26)
  mail.bankNote:SetPoint("RIGHT", mail.Inset, "RIGHT", -6, 0)
  -- hover the note to see every bank item that should go to someone else
  mail.bankHover = CreateFrame("Frame", nil, mail)
  mail.bankHover:SetPoint("TOPLEFT", mail.bankNote, "TOPLEFT", -2, 3)
  mail.bankHover:SetPoint("BOTTOMRIGHT", mail.bankNote, "BOTTOMRIGHT", 2, -3)
  mail.bankHover:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Still in your bank")
    for _, e in ipairs(mail.bankItems or {}) do
      local name, q = ns.ItemName(e.id)
      local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
      local left = "|T" .. ns.ItemIcon(e.id) .. ":14:14|t " .. ((qc and qc.hex or "|cffffffff") .. name .. "|r") .. " x" .. e.count
      GameTooltip:AddDoubleLine(left, "» " .. ns.TooltipCharName(e.home), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddLine("Take them out with the Bank helper's \"Take out to bags\", then come back here.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  mail.bankHover:SetScript("OnLeave", GameTooltip_Hide)

  -- letters in this mailbox that expire soon: one click returns (own characters) or takes them
  mail.expire = CreateFrame("Button", nil, mail, "UIPanelButtonTemplate")
  mail.expire:SetSize(70, 20)
  mail.expire:SetPoint("BOTTOMRIGHT", mail.Inset, "BOTTOMRIGHT", -4, 42)
  mail.expire:SetScript("OnClick", function()
    mail.status:SetText(ns.RescueInboxLetter(ns.MAIL_REMIND_DAYS))
  end)
  mail.expire:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Mail expiring here")
    GameTooltip:AddLine("Handles the soonest letter that expires within " .. ns.MAIL_REMIND_DAYS .. " days, one per click:", 1, 1, 1, true)
    GameTooltip:AddLine("· from one of your characters: returned to it, free, 30 days again", 1, 1, 1, true)
    GameTooltip:AddLine("· anything else: its items and money go to your bags, ready to mail again", 1, 1, 1, true)
    GameTooltip:AddLine("COD letters are never touched.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  mail.expire:SetScript("OnLeave", GameTooltip_Hide)
  mail.expireNote = Text(mail, "GameFontHighlightSmall")
  mail.expireNote:SetPoint("LEFT", mail.Inset, "BOTTOMLEFT", 6, 52)
  mail.expireNote:SetPoint("RIGHT", mail.expire, "LEFT", -4, 0)

  mail.postage = Text(mail, "GameFontNormalSmall")
  mail.postage:SetPoint("BOTTOMLEFT", mail.Inset, "BOTTOMLEFT", 6, 8)

  -- gold above the reserve » gold character
  mail.gold = CreateFrame("Button", nil, mail, "UIPanelButtonTemplate")
  mail.gold:SetSize(70, 20)
  mail.gold:SetPoint("BOTTOMRIGHT", mail.Inset, "BOTTOMRIGHT", -4, 64)
  mail.gold:SetText("Gold")
  mail.gold:SetScript("OnClick", function() AttachGold() end)
  mail.gold:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Send gold")
    GameTooltip:AddLine(("Fills in a mail with everything above your %s reserve for your gold character. Set both in the Sell tab."):format(
      GetMoneyString(ns.db.ui.goldReserve or 0, true)), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  mail.gold:SetScript("OnLeave", GameTooltip_Hide)
  mail.goldNote = Text(mail, "GameFontHighlightSmall")
  mail.goldNote:SetPoint("LEFT", mail.Inset, "BOTTOMLEFT", 6, 74)
  mail.goldNote:SetPoint("RIGHT", mail.gold, "LEFT", -4, 0)

  -- collect the inbox by filter
  mail.collect = CreateFrame("Button", nil, mail, "UIPanelButtonTemplate")
  mail.collect:SetSize(70, 20)
  mail.collect:SetPoint("BOTTOMRIGHT", mail.Inset, "BOTTOMRIGHT", -4, 88)
  mail.collect:SetText("Collect")
  mail.collect:SetScript("OnClick", function() ns.StartCollect() end)
  local filter = CreateFrame("DropdownButton", nil, mail, "WowStyle1DropdownTemplate")
  filter:SetPoint("RIGHT", mail.collect, "LEFT", -4, 0)
  filter:SetWidth(170)
  filter:SetupMenu(function(_, root)
    root:CreateTitle("Collect from the inbox")
    for _, f in ipairs(ns.COLLECT_FILTERS) do
      root:CreateRadio(f.text, function() return (ns.db.ui.collectFilter or "mine") == f.key end,
        function() ns.db.ui.collectFilter = f.key end)
    end
  end)
  mail.collectFilter = filter

  mail.status = Text(mail, "GameFontDisableSmall")
  mail.status:SetPoint("BOTTOMLEFT", mail, "BOTTOMLEFT", 12, 8)
  mail.status:SetPoint("RIGHT", mail, "RIGHT", -150, 0)
  mail.status:SetWordWrap(false)

  local open = CreateFrame("Button", nil, mail, "UIPanelButtonTemplate")
  open:SetSize(56, 20)
  open:SetPoint("BOTTOMRIGHT", -6, 4)
  open:SetText("Plan")
  open:SetScript("OnClick", function() ns.UI.Show("plan") end)

  mail.sendAll = CreateFrame("Button", nil, mail, "UIPanelButtonTemplate")
  mail.sendAll:SetSize(80, 20)
  mail.sendAll:SetPoint("RIGHT", open, "LEFT", -2, 0)
  mail.sendAll:SetText("Send all")
  mail.sendAll:SetScript("OnClick", function()
    if chain then StopChain("Stopped.") else ConfirmSendAll() end
  end)
  mail.sendAll:SetMotionScriptsWhileDisabled(true)
  mail.sendAll:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Send all")
    GameTooltip:AddLine("Sends everything listed, 12 stacks per mail, recipient by recipient. Asks first; click again to stop.", 1, 1, 1, true)
    if sendAllBlocked then GameTooltip:AddLine("The game blocked automatic sending this session. Use Attach, then Send.", 1, 0.4, 0.4, true) end
    GameTooltip:Show()
  end)
  mail.sendAll:SetScript("OnLeave", GameTooltip_Hide)

  -- Leave room at the bottom of the inset for the notes
  mail.Inset:SetPoint("BOTTOMRIGHT", mail, "BOTTOMRIGHT", -6, 26)
  box:SetPoint("BOTTOMRIGHT", mail.Inset, "BOTTOMRIGHT", -20, 112)

  -- listen only while the panel is open
  local ev = CreateFrame("Frame", nil, mail)
  local MAIL_EVENTS = { "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS", "MAIL_INBOX_UPDATE" }
  mail:HookScript("OnShow", function() for _, e in ipairs(MAIL_EVENTS) do ev:RegisterEvent(e) end end)
  mail:HookScript("OnHide", function() ev:UnregisterAllEvents() end)
  ev:SetScript("OnEvent", function(_, e)
    if e == "MAIL_SEND_SUCCESS" and not chain then mail.status:SetText("Sent.") end
    RefreshMailSoon()
  end)
end

local hookedMailFrame
ns.On("MAIL_OPEN", function()
  if not ns.db.ui.mailPanel or not MailFrame then return end
  if not mail then CreateMail() end
  -- Close with the mailbox even when the game doesn't send MAIL_CLOSED (walking away, Escape)
  if not hookedMailFrame then
    hookedMailFrame = true
    MailFrame:HookScript("OnHide", function()
      if chain then StopChain("Stopped: mailbox closed.") end
      if collect then StopCollect() end
      if mail then mail:Hide() end
    end)
  end
  mail:ClearAllPoints()
  mail:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 4, 0)
  mail.status:SetText("")
  mail:Show()
  -- Options: send everything on opening the mailbox, without asking
  if ns.db.ui.autoSend and not ns.me.ignoreSource then
    C_Timer.After(1.5, function()
      if mail:IsShown() and not chain and not collect and not sendAllBlocked and not InCombatLockdown()
        and MAX_SEND - FreeAttachmentSlots() == 0 and (Outgoing()[1] or ns.GoldToSend()) then
        mail.status:SetText("Sending automatically... click Stop to stop.")
        ns.StartSendAll(true)
      end
    end)
  end
end)
ns.On("MAIL_CLOSE", function()
  if chain then StopChain("Stopped: mailbox closed.") end
  if collect then StopCollect() end
  if mail then mail:Hide() end
end)
ns.On("DATA", RefreshMailSoon)

---------------------------------------------------------------------------
-- Bank helper
---------------------------------------------------------------------------
local bank

-- Demo mode: close both helpers
function ns.HideHelpers()
  if mail then mail:Hide() end
  if bank then bank:Hide() end
end

local function FlattenOutgoing(bagList)
  local list, byTarget = {}, {}
  for key, stacks in pairs(ns.OutgoingSlots(bagList)) do
    byTarget[key] = #stacks
    for _, s in ipairs(stacks) do list[#list + 1] = s end
  end
  return list, byTarget
end

local function RefreshBank()
  if not bank or not bank:IsShown() then return end
  local homeStacks = ns.HomeSlotsInBags()
  local out, byTarget = FlattenOutgoing(ns.BANK_BAGS)
  local freeBank, freeBags = #ns.EmptySlots(ns.BANK_BAGS), #ns.EmptySlots(ns.GENERAL_BAGS)

  bank.depositText:SetText(#homeStacks > 0
    and ("|cff40ff40%d stack(s)|r in your bags live on this character.\nFree bank slots: %d"):format(#homeStacks, freeBank)
    or "|cff9d9d9dNothing in your bags has this character as its home.|r")
  bank.deposit:SetEnabled(#homeStacks > 0 and freeBank > 0)

  local lines, keys = {}, {}
  for key in pairs(byTarget) do keys[#keys + 1] = key end
  table.sort(keys)
  for i, key in ipairs(keys) do
    if i > 6 then lines[#lines + 1] = ("... and %d more"):format(#keys - 6); break end
    lines[#lines + 1] = ("» %s: %d stack(s)"):format(ns.TooltipCharName(key), byTarget[key])
  end
  if #out > 0 then
    bank.withdrawText:SetText(("|cffffa040%d stack(s)|r in your bank belong to others.\nFree bag slots: %d\n"):format(#out, freeBags) .. table.concat(lines, "\n"))
  else
    bank.withdrawText:SetText("|cff9d9d9dYour bank holds nothing for other characters.|r")
  end
  bank.withdraw:SetEnabled(#out > 0 and freeBags > 0)
end
local RefreshBankSoon = Throttled(RefreshBank)

local function SaveBankPos()
  local point, _, relPoint, x, y = bank:GetPoint(1)
  ns.db.ui.bankPoint = { point, relPoint, x, y }
end

local function CreateBank()
  bank = SidePanel("BankDistroBankPanel", "BankDistro · Bank", 300, 370)
  bank:SetMovable(true)
  bank:SetClampedToScreen(true)
  bank:RegisterForDrag("LeftButton")
  bank:SetScript("OnDragStart", bank.StartMoving)
  bank:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SaveBankPos() end)
  bank:SetScript("OnShow", RefreshBank)

  local h1 = Text(bank, "GameFontNormal")
  h1:SetPoint("TOPLEFT", bank.Inset, "TOPLEFT", 10, -10)
  h1:SetText("Store here")
  bank.depositText = Text(bank, "GameFontHighlightSmall")
  bank.depositText:SetPoint("TOPLEFT", h1, "BOTTOMLEFT", 0, -6)
  bank.depositText:SetPoint("RIGHT", bank.Inset, "RIGHT", -10, 0)
  bank.deposit = CreateFrame("Button", nil, bank, "UIPanelButtonTemplate")
  bank.deposit:SetSize(150, 22)
  bank.deposit:SetPoint("TOPLEFT", bank.depositText, "BOTTOMLEFT", 0, -8)
  bank.deposit:SetText("Deposit to bank")
  bank.deposit:SetScript("OnClick", function()
    local moved, skipped = ns.MoveStacks(ns.HomeSlotsInBags(), ns.BANK_BAGS)
    bank.status:SetText(("Deposited %d stack(s).%s"):format(moved, skipped > 0 and " Bank is full." or ""))
  end)

  local h2 = Text(bank, "GameFontNormal")
  h2:SetPoint("TOPLEFT", bank.deposit, "BOTTOMLEFT", 0, -18)
  h2:SetText("Send away")
  bank.withdrawText = Text(bank, "GameFontHighlightSmall")
  bank.withdrawText:SetPoint("TOPLEFT", h2, "BOTTOMLEFT", 0, -6)
  bank.withdrawText:SetPoint("RIGHT", bank.Inset, "RIGHT", -10, 0)
  bank.withdraw = CreateFrame("Button", nil, bank, "UIPanelButtonTemplate")
  bank.withdraw:SetSize(150, 22)
  bank.withdraw:SetPoint("TOPLEFT", bank.withdrawText, "BOTTOMLEFT", 0, -8)
  bank.withdraw:SetText("Take out to bags")
  bank.withdraw:SetScript("OnClick", function()
    local stacks = FlattenOutgoing(ns.BANK_BAGS)
    local moved, skipped = ns.MoveStacks(stacks, ns.GENERAL_BAGS)
    bank.status:SetText(("Took out %d stack(s).%s"):format(moved, skipped > 0 and " Bags are full, so mail these first." or " Now visit a mailbox."))
  end)

  bank.status = Text(bank, "GameFontDisableSmall")
  bank.status:SetPoint("BOTTOMLEFT", bank, "BOTTOMLEFT", 12, 8)
  bank.status:SetPoint("RIGHT", bank, "RIGHT", -12, 0)
  bank.status:SetWordWrap(false)

  local ev = CreateFrame("Frame", nil, bank)
  bank:HookScript("OnShow", function()
    ev:RegisterEvent("BAG_UPDATE_DELAYED")
    ev:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
  end)
  bank:HookScript("OnHide", function() ev:UnregisterAllEvents() end)
  ev:SetScript("OnEvent", RefreshBankSoon)
end

ns.On("BANK_OPEN", function()
  if not ns.db.ui.bankPanel then return end
  if not bank then CreateBank() end
  bank:ClearAllPoints()
  local pt = ns.db.ui.bankPoint
  if not ns.RestorePoint(bank, pt) then bank:SetPoint("LEFT", UIParent, "LEFT", 40, 60) end
  bank.status:SetText("Bank contents recorded.")
  bank:Show()
end)
ns.On("BANK_CLOSE", function() if bank then bank:Hide() end end)
ns.On("DATA", RefreshBankSoon)
