-- BankDistro: item values (Auctionator prices; vendor or disenchant value without one)
local ADDON, ns = ...

local CALLER = "BankDistro"
local POSTAGE = 30 -- copper per attachment in Forever

ns.POSTAGE = POSTAGE

-- Auctionator's price API, or nil when Auctionator isn't loaded
local function API()
  local a = _G.Auctionator
  local v1 = a and a.API and a.API.v1
  return v1 and v1.GetAuctionPriceByItemID and v1 or nil
end

function ns.HasPrices() return API() ~= nil end

local function Call(name, id)
  local v1 = API()
  local fn = v1 and v1[name]
  if not fn then return nil end
  local ok, v = pcall(fn, CALLER, id)
  if ok and type(v) == "number" and v > 0 then return v end
end

function ns.AHPrice(id) return Call("GetAuctionPriceByItemID", id) end
function ns.DisenchantPrice(id) return Call("GetDisenchantPriceByItemID", id) end

function ns.VendorPrice(id)
  local p = select(11, C_Item.GetItemInfo(id))
  if p and p > 0 then return p end
  return Call("GetVendorPriceByItemID", id)
end

-- What an item fetches without the auction house: its vendor price or, for gear, what it
-- disenchants into (Auctionator's disenchant price), whichever is more.
function ns.NoAHValue(id)
  return math.max(ns.VendorPrice(id) or 0, ns.DisenchantPrice(id) or 0)
end

-- Value of one item: Auctionator's auction price; with no auction price, or for a bound copy
-- that can't go on the auction house, the vendor or disenchant value.
function ns.UnitValue(id, bound)
  if not bound then
    local ah = ns.AHPrice(id)
    if ah then return ah end
  end
  return ns.NoAHValue(id)
end

-- Value of count items, bound of them soulbound.
function ns.Value(id, count, bound)
  count = count or 1
  bound = math.min(bound or 0, count)
  local value = ns.UnitValue(id) * (count - bound)
  if bound > 0 then value = value + ns.UnitValue(id, true) * bound end
  return value
end

-- True when selling this stack to a vendor right here is worth as much as mailing it
-- (auction value <= vendor value + postage). Grey items are never worth mailing.
function ns.SkipMail(id, count)
  if not ns.db or not ns.db.ui.vendorCheck then return false end
  local info = ns.db.items[id]
  if info and info.q == 0 then return true end
  local ah = ns.AHPrice(id)
  if not ah then return false end
  local vendor = ns.VendorPrice(id) or 0
  return ah * count <= vendor * count + POSTAGE
end

-- Compact money text: 12g 34s, 5s 20c, 75c
function ns.ShortMoney(v)
  v = math.floor(v or 0)
  local g, s, c = math.floor(v / 10000), math.floor(v / 100) % 100, v % 100
  local G, S, C = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
  if g >= 100 then return BreakUpLargeNumbers(g) .. G end
  if g > 0 then return g .. G .. (s > 0 and (" " .. s .. S) or "") end
  if s > 0 then return s .. S .. (c > 0 and (" " .. c .. C) or "") end
  return c .. C
end

-- Total value of everything a character holds
function ns.CharValue(key)
  local c = ns.db.chars[key]
  local total = 0
  if not c then return 0 end
  for _, b in ipairs(ns.BUCKETS) do
    for id, n in pairs(c[b] or {}) do
      total = total + ns.Value(id, n, ns.IsBound(c, id, b) and n or 0)
    end
  end
  return total
end
