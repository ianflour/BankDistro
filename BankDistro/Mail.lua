-- BankDistro: mail expiry and the mail log.
-- Every character's letters are recorded with their expiry (when its mailbox is opened, and right away
-- for mail you send to your own characters). Letters close to expiring are listed with what to do:
-- a letter from one of your characters can be returned to it (free, fresh 30 days); anything else has
-- to be taken and sent again. Every mail you send or return is logged with its contents.
local ADDON, ns = ...

local DAY = 86400
local MAIL_DAYS, COD_DAYS = 30, 3
local LOG_MAX = 500
ns.MAIL_REMIND_DAYS = 7 -- listed as "resend soon" and mentioned at login
ns.MAIL_POPUP_DAYS = 2  -- pop-up warning

---------------------------------------------------------------------------
-- Letters
---------------------------------------------------------------------------
-- A letter that just arrived in c's mailbox (mail is delivered instantly between your own characters)
function ns.AddLetter(c, from, subject, items, money, cod, returned)
  local copy = {}
  for id, n in pairs(items or {}) do copy[id] = n end
  local exp = time() + (cod and COD_DAYS or MAIL_DAYS) * DAY
  c.letters = c.letters or {}
  table.insert(c.letters, { from = from, subject = subject, exp = exp, items = copy, money = money, cod = cod,
    returned = returned or nil, canReply = true })
  if not c.mailExpiry or exp < c.mailExpiry then c.mailExpiry = exp end
end

-- Seconds until a letter expires (negative: already gone)
function ns.LetterSecondsLeft(letter) return letter.exp - time() end

function ns.FormatTimeLeft(sec)
  if sec <= 0 then return "|cff9d9d9dexpired|r" end
  local text
  if sec < DAY then text = math.max(1, math.floor(sec / 3600)) .. "h"
  else text = math.floor(sec / DAY) .. "d" end
  if sec <= ns.MAIL_POPUP_DAYS * DAY then return "|cffff4040" .. text .. "|r" end
  if sec <= ns.MAIL_REMIND_DAYS * DAY then return "|cffffa040" .. text .. "|r" end
  return text
end

-- Is this letter (in ownerKey's mailbox, default: yours) from another of your characters,
-- so returning it gives it a fresh timer?
function ns.CanReturnLetter(letter, ownerKey)
  if letter.returned or letter.canReply == false or letter.cod then return false end
  local key = letter.from and ns.FindCharByMailName(letter.from)
  return key ~= nil and key ~= (ownerKey or ns.meKey)
end

-- What to do before a letter in ownerKey's mailbox expires
function ns.LetterAdvice(letter, ownerKey)
  if letter.cod then return "COD: pay or return it" end
  if ns.CanReturnLetter(letter, ownerKey) then return "Return it to " .. letter.from .. " (free, fresh 30 days)" end
  return "Take it and mail it again"
end

-- Every recorded letter on every shown character: { key, letter }, soonest first.
-- Characters known only through Syndicator get one row with their earliest expiry.
function ns.AllLetters()
  local rows, now = {}, time()
  for _, key in ipairs(ns.SortedChars(false, false, true)) do
    local c = ns.db.chars[key]
    if c.letters then
      for _, l in ipairs(c.letters) do
        if l.exp > now - DAY then rows[#rows + 1] = { key = key, letter = l } end
      end
    elseif c.mailExpiry and c.mail and next(c.mail) then
      rows[#rows + 1] = { key = key, letter = { exp = c.mailExpiry, items = c.mail, unknown = true } }
    end
  end
  table.sort(rows, function(a, b) return a.letter.exp < b.letter.exp end)
  return rows
end

-- Letters expiring within `days` (not yet expired)
function ns.ExpiringLetters(days)
  local out, now = {}, time()
  for _, r in ipairs(ns.AllLetters()) do
    local left = r.letter.exp - now
    if left > 0 and left <= days * DAY then out[#out + 1] = r end
  end
  return out
end

-- Earliest expiry on a character, in whole days (Overview / Characters / login warnings)
function ns.MailDaysLeft(c)
  local soonest
  if c.letters then
    for _, l in ipairs(c.letters) do
      if not soonest or l.exp < soonest then soonest = l.exp end
    end
  elseif c.mail and next(c.mail) then
    soonest = c.mailExpiry
  end
  if not soonest then return nil end
  return math.max(0, math.ceil((soonest - time()) / DAY))
end

-- "|T..|t x20 |T..|t x5 +2" for a letter's items
function ns.LetterContents(items, money, max)
  local parts, n = {}, 0
  max = max or 6
  for id, count in pairs(items or {}) do
    n = n + 1
    if n <= max then parts[#parts + 1] = "|T" .. ns.ItemIcon(id) .. ":16:16|t x" .. count end
  end
  if n > max then parts[#parts + 1] = "+" .. (n - max) end
  if money then parts[#parts + 1] = GetMoneyString(money, true) end
  return table.concat(parts, "  ")
end

---------------------------------------------------------------------------
-- Mail log
---------------------------------------------------------------------------
function ns.LogMail(kind, to, toKey, subject, items, money, cod)
  if ns.demo then return end
  local log = ns.db.mailLog
  local copy = {}
  for id, n in pairs(items or {}) do copy[id] = n end
  log[#log + 1] = { t = time(), kind = kind, from = ns.meKey, to = to, toKey = toKey, subject = subject,
    items = copy, money = money, cod = cod }
  while #log > LOG_MAX do table.remove(log, 1) end
end

function ns.ClearMailLog()
  wipe(ns.db.mailLog)
  ns.Changed()
end

---------------------------------------------------------------------------
-- At the mailbox: the soonest-expiring letter here, and what one click does to it
---------------------------------------------------------------------------
-- Inbox index of the soonest letter here that expires within `days`, with its header details
function ns.SoonestInboxLetter(days)
  if not GetInboxNumItems then return nil end
  local best
  for i = 1, GetInboxNumItems() do
    local _, _, sender, subject, money, cod, daysLeft, hasItem, _, wasReturned, _, canReply = GetInboxHeaderInfo(i)
    if (hasItem or (money and money > 0)) and daysLeft and daysLeft <= days and (not best or daysLeft < best.daysLeft) then
      best = { index = i, from = sender, subject = subject, daysLeft = daysLeft, money = money,
        cod = cod and cod > 0 and cod or nil, returned = wasReturned, canReply = canReply }
    end
  end
  if best then best.exp = time() + math.floor(best.daysLeft * DAY) end
  return best
end

-- How many letters here expire within `days`, and the soonest daysLeft
function ns.CountExpiringHere(days)
  if not GetInboxNumItems then return 0 end
  local n, soonest = 0, nil
  for i = 1, GetInboxNumItems() do
    local _, _, _, _, money, _, daysLeft, hasItem = GetInboxHeaderInfo(i)
    if (hasItem or (money and money > 0)) and daysLeft and daysLeft <= days then
      n = n + 1
      if not soonest or daysLeft < soonest then soonest = daysLeft end
    end
  end
  return n, soonest
end

-- Return it to your character if possible, otherwise take everything out of it. COD letters are left alone.
function ns.RescueInboxLetter(days)
  if InCombatLockdown() then return "In combat." end
  local l = ns.SoonestInboxLetter(days)
  if not l then return "Nothing here expires soon." end
  if l.cod then return ("Letter from %s is COD: open it and pay or return it yourself."):format(l.from or "?") end
  if ns.CanReturnLetter(l) then
    ReturnInboxItem(l.index) -- logged by the hook below
    return ("Returned the letter to %s: it has 30 days again."):format(l.from)
  end
  if AutoLootMailItem then AutoLootMailItem(l.index) else
    TakeInboxMoney(l.index)
    TakeInboxItem(l.index, 1)
  end
  return "Took the letter's contents. Mail them on from the list above."
end

-- Returning a letter (with our button or Blizzard's) puts it back in the sender's mailbox for 30 days
if ReturnInboxItem then
  hooksecurefunc("ReturnInboxItem", function(index)
    if ns.demo or not ns.me then return end
    local _, _, sender, subject, money, cod, _, hasItem = GetInboxHeaderInfo(index)
    if not sender then return end
    local items = {}
    if hasItem then
      for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
        local _, itemID, _, count = GetInboxItem(index, a)
        if itemID then items[itemID] = (items[itemID] or 0) + (count or 1) end
      end
    end
    money = money and money > 0 and money or nil
    local key = ns.FindCharByMailName(sender)
    ns.LogMail("returned", sender, key, subject, items, money, nil)
    if key and key ~= ns.meKey then
      local c = ns.db.chars[key]
      c.mail = c.mail or {}
      for id, n in pairs(items) do
        if not ns.IsIgnoredID(id) then c.mail[id] = (c.mail[id] or 0) + n end
      end
      ns.AddLetter(c, ns.me.name, subject, items, money, nil, true)
    end
    ns.Changed()
  end)
end

---------------------------------------------------------------------------
-- Collecting the inbox by filter
---------------------------------------------------------------------------
ns.COLLECT_FILTERS = {
  { key = "mine", text = "From my characters" },
  { key = "all", text = "Everything" },
  { key = "gold", text = "Gold only" },
  { key = "items", text = "Letters with items" },
  { key = "ah", text = "Auction House" },
}

-- Does inbox letter i match the filter? COD letters never do (paying is always your own decision).
function ns.InboxMatches(i, filter)
  local _, _, sender, _, money, cod, _, hasItem = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 then return false end
  money = money or 0
  if not hasItem and money == 0 then return false end
  if filter == "gold" then return money > 0 end
  if filter == "items" then return hasItem and true or false end
  if filter == "mine" then
    local key = sender and ns.FindCharByMailName(sender)
    return key ~= nil and key ~= ns.meKey and not ns.db.chars[key].isGuild
  end
  if filter == "ah" then return GetInboxInvoiceInfo ~= nil and GetInboxInvoiceInfo(i) ~= nil end
  return true
end

---------------------------------------------------------------------------
-- Gold routing: everything above the reserve goes to the gold character
---------------------------------------------------------------------------
-- Returns charKey, copper to send (whole gold), or nil
function ns.GoldToSend()
  local key = ns.db.ui.goldChar
  local c = key and ns.db.chars[key]
  if not c or key == ns.meKey or c.isGuild or not ns.me or c.faction ~= ns.me.faction then return nil end
  local amount = GetMoney() - (ns.db.ui.goldReserve or 0) - (ns.POSTAGE or 30)
  amount = math.floor(amount / 10000) * 10000
  if amount < 10000 then return nil end
  return key, amount
end

---------------------------------------------------------------------------
-- Pop-up warning: letters expiring within 2 days (each letter once per session)
---------------------------------------------------------------------------
StaticPopupDialogs["BANKDISTRO_MAIL_EXPIRING"] = {
  text = "|cffff4040Mail is about to expire|r\n\n%s\n\nReturn letters from your own characters, or take the items and mail them again.",
  button1 = "Show mail",
  button2 = OKAY,
  OnAccept = function() ns.UI.Show("mail") end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  showAlert = true,
}

local warned = {}

local function CheckPopup()
  if ns.demo or not ns.me or not ns.db.ui.mailPopup then return end
  if InCombatLockdown() then return end -- try again on the next check
  local lines, fresh = {}, false
  for _, r in ipairs(ns.ExpiringLetters(ns.MAIL_POPUP_DAYS)) do
    local id = r.key .. ":" .. r.letter.exp
    if not warned[id] then fresh = true end
    warned[id] = true
    if #lines < 8 then
      lines[#lines + 1] = ("%s  %s  %s"):format(ns.FormatTimeLeft(ns.LetterSecondsLeft(r.letter)),
        ns.TooltipCharName(r.key), r.letter.from and ("from " .. r.letter.from) or "")
    end
  end
  if fresh then StaticPopup_Show("BANKDISTRO_MAIL_EXPIRING", table.concat(lines, "\n")) end
end
ns.CheckMailPopup = CheckPopup

ns.On("READY", function()
  C_Timer.After(8, CheckPopup)
  C_Timer.NewTicker(15 * 60, CheckPopup)
end)
