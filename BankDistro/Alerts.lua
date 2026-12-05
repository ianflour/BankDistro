-- BankDistro: login warnings (mail about to expire, banks not checked lately, full bankers)
local ADDON, ns = ...


local function IsHome(key)
  for _, v in pairs(ns.db.rules.cat) do if v == key then return true end end
  for _, v in pairs(ns.db.rules.item) do if v == key then return true end end
  return key == ns.SellChar()
end

function ns.CollectWarnings()
  local lines = {}
  local stale = {}
  for _, key in ipairs(ns.SortedChars(false)) do
    local c = ns.db.chars[key]
    local name = ns.TooltipCharName(key)
    local days = ns.MailDaysLeft(c)
    if days and days <= ns.MAIL_REMIND_DAYS then
      lines[#lines + 1] = ("|cffff5050Mail on %s expires in %d day(s).|r Return it or send it again: see /bd mail."):format(name, days)
    end
    if IsHome(key) then
      if ns.IsStale(c) and key ~= ns.meKey then stale[#stale + 1] = name end
      if c.bankSpace and c.bankSpace.free < 5 then
        lines[#lines + 1] = ("|cffffa040%s's bank is almost full (%d free).|r"):format(name, c.bankSpace.free)
      end
    end
  end
  if #stale > 0 then
    lines[#lines + 1] = "Banks not opened for 7+ days: " .. table.concat(stale, ", ") .. ". Counts may be out of date."
  end
  return lines
end

ns.On("READY", function()
  C_Timer.After(6, function()
    if not ns.db.ui.warnings then return end
    for _, line in ipairs(ns.CollectWarnings()) do ns.Print(line) end
  end)
end)
