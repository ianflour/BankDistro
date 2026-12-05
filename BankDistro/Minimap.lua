-- BankDistro: minimap button (drag around the minimap; left-click opens, right-click options)
local ADDON, ns = ...

local ICON = "Interface\\Icons\\INV_Misc_Bag_10_Blue"
local btn

local function UpdatePosition()
  local angle = math.rad(ns.db.ui.minimap.angle or 200)
  local x, y = math.cos(angle), math.sin(angle)
  local r = Minimap:GetWidth() / 2 + 5
  local shape = _G.GetMinimapShape and _G.GetMinimapShape() or "ROUND" -- set by minimap addons
  if shape == "SQUARE" then
    -- push to the square's edge instead of the circle
    x = math.max(-1, math.min(1, x * 1.42))
    y = math.max(-1, math.min(1, y * 1.42))
  end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", x * r, y * r)
end

local function OnDragUpdate()
  local mx, my = Minimap:GetCenter()
  local px, py = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  px, py = px / scale, py / scale
  ns.db.ui.minimap.angle = math.deg(math.atan2(py - my, px - mx)) % 360
  UpdatePosition()
end

local function Create()
  btn = CreateFrame("Button", "BankDistroMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(Minimap:GetFrameLevel() + 8)
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local overlay = btn:CreateTexture(nil, "OVERLAY")
  overlay:SetSize(53, 53)
  overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  overlay:SetPoint("TOPLEFT")

  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture(ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  icon:SetPoint("TOPLEFT", 7, -6)
  btn.icon = icon

  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then ns.OpenOptions() else ns.UI.Toggle() end
  end)
  btn:SetScript("OnMouseDown", function() icon:SetTexCoord(0, 1, 0, 1) end)
  btn:SetScript("OnMouseUp", function() icon:SetTexCoord(0.05, 0.95, 0.05, 0.95) end)
  btn:SetScript("OnDragStart", function(self)
    self:LockHighlight()
    self:SetScript("OnUpdate", OnDragUpdate)
    GameTooltip:Hide()
  end)
  btn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    self:UnlockHighlight()
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
  end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("BankDistro")
    GameTooltip:AddLine("Left-click: open the panel", 1, 1, 1)
    GameTooltip:AddLine("Right-click: options", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", GameTooltip_Hide)

  UpdatePosition()
end

---------------------------------------------------------------------------
-- Optional: no libraries are bundled. If another addon already loaded LibDataBroker /
-- LibDBIcon, BankDistro registers with them instead, so it shows up in data-text bars
-- (ElvUI, Titan Panel...) and minimap-button collectors. Otherwise the button above is used.
---------------------------------------------------------------------------
local dbIcon

local function LibTooltip(tt)
  tt:AddLine("BankDistro")
  tt:AddLine("Left-click: open the panel", 1, 1, 1)
  tt:AddLine("Right-click: options", 1, 1, 1)
end

local function RegisterWithLibraries()
  local stub = _G.LibStub
  local ldb = stub and stub("LibDataBroker-1.1", true)
  if not ldb then return end
  local obj = ldb:NewDataObject(ADDON, {
    type = "launcher",
    text = "BankDistro",
    icon = ICON,
    OnClick = function(_, button)
      if button == "RightButton" then ns.OpenOptions() else ns.UI.Toggle() end
    end,
    OnTooltipShow = LibTooltip,
  })
  local icon = obj and stub("LibDBIcon-1.0", true)
  if icon then
    local mm = ns.db.ui.minimap
    mm.minimapPos = mm.minimapPos or mm.angle
    icon:Register(ADDON, obj, mm)
    dbIcon = icon
  end
end

function ns.UpdateMinimapButton()
  if dbIcon then
    if ns.db.ui.minimap.hide then dbIcon:Hide(ADDON) else dbIcon:Show(ADDON) end
    return
  end
  if ns.db.ui.minimap.hide then
    if btn then btn:Hide() end
    return
  end
  if not btn then Create() end
  btn:Show()
  UpdatePosition()
end

ns.On("READY", function()
  RegisterWithLibraries()
  ns.UpdateMinimapButton()
end)
