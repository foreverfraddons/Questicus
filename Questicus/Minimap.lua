-- Questicus minimap button: left-click the guide, shift-click the arrow, right-click options.
-- Drag it around the minimap edge; the spot is saved in QuesticusDB.minimap.angle.
local Q = Questicus
local L = Q.L
local MM = {}
Q.Minimap = MM

local btn

-- EllesmereUI's minimap (EllesmereUIMinimap) draws addon buttons as a flat black square with the icon inside:
-- the button wears that look when it's loaded, the round tracking ring otherwise
function MM.EllesmereLook()
  if not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUIMinimap")
    or IsAddOnLoaded and IsAddOnLoaded("EllesmereUIMinimap")) then return false end
  return true
end
local function square()
  return GetMinimapShape and GetMinimapShape() == "SQUARE" or false
end

local function place()
  if not btn then return end
  local deg = Q.db.minimap.angle or 200
  local CC = _G.CommandCenter
  local x, y
  if CC and CC.MinimapEdge then
    x, y = CC.MinimapEdge(deg, 10)   -- Command Center's minimap: follows its shape (square / rounded / round)
  elseif square() then
    -- a square minimap: along its edge (the bigger of the two reaches the side)
    local a, r = math.rad(deg), (Minimap:GetWidth() / 2) + (btn.sq and 2 or 10)
    local c, s = math.cos(a), math.sin(a)
    local m = math.max(math.abs(c), math.abs(s))
    x, y = c / m * r, s / m * r
  else
    local a, r = math.rad(deg), (Minimap:GetWidth() / 2) + 10
    x, y = math.cos(a) * r, math.sin(a) * r
  end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function dragUpdate()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  cx, cy = cx / s, cy / s
  Q.db.minimap.angle = math.deg((math.atan2 or math.atan)(cy - my, cx - mx)) % 360
  place()
end

local function build()
  btn = CreateFrame("Button", "QuesticusMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
  btn:RegisterForDrag("LeftButton")

  if MM.EllesmereLook() then
    -- EllesmereUI's look: a 24 px black box, the icon 3 px inside it, its edges trimmed
    btn.sq = true
    btn:SetSize(24, 24)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    btn.bg = bg
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(Q.MEDIA .. "icon")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    btn.icon = icon
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
  else
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(Q.MEDIA .. "icon")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    btn.icon = icon
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
  end

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      if Q.ShowOptions then Q:ShowOptions() end
    elseif button == "MiddleButton" or IsShiftKeyDown() then
      if Q.ToggleArrow then Q:ToggleArrow() end
    else
      if Q.ToggleGuide then Q:ToggleGuide() end
    end
  end)
  btn:SetScript("OnDragStart", function(s) s:SetScript("OnUpdate", dragUpdate) end)
  btn:SetScript("OnDragStop", function(s) s:SetScript("OnUpdate", nil) end)
  btn:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_LEFT")
    GameTooltip:AddLine("Questicus", 0.25, 0.82, 0.79)
    GameTooltip:AddLine(L["Left-click: show / hide the guide"], 1, 1, 1)
    GameTooltip:AddLine(L["Shift-click: EverArrow settings (the arrow)"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: options"], 1, 1, 1)
    GameTooltip:AddLine(L["Drag to move"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local CC = _G.CommandCenter
  if CC and CC.OnMinimapChange then CC:OnMinimapChange(place) end
  place()
end

function MM:Refresh()
  if Q.db.minimap.hide or Q.Broker and Q.Broker.HidesMinimap() then
    if btn then btn:Hide() end
    return
  end
  if not btn then build() end
  place()
  btn:Show()
end

-- is it there; asked for, it comes, also from under a data bar that hides it (Broker.lua)
function MM.On() return not Q.db.minimap.hide and not (Q.Broker and Q.Broker.HidesMinimap()) end
function MM.Set(v)
  Q.db.minimap.hide = not v
  if v and Q.Broker and Q.Broker.HidesMinimap() then Q.Broker.SetNoMinimap(false) end
  MM:Refresh()
end
Q:On("PLAYER_LOGIN", function() MM:Refresh() end)
Q:Command("minimap", "show / hide the minimap button", function()
  MM.Set(not MM.On())
end)
