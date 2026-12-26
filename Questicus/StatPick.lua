-- Which stats matter most to you and which weapons you use (a window of its own since the setup asks as you play, 2026-12-26): from the
-- Setup page and Options > Stat weights. Gear upgrades and quest rewards follow it.
local Q = Questicus
local T = Q.T
local L = Q.L
local SW = {}
Q.StatPick = SW
local W, H = 660, 430
local function pr() return Q.prefs end
local function label(p, text, x, y)
  local l = T.Text(p, 13, T.c.text)
  l:SetPoint("TOPLEFT", x, y)
  l:SetText(L[text])
  return l
end

local function pageStats(p)
  local say = T.Text(p, 12, T.c.dim)
  say:SetPoint("TOPLEFT", 24, -44)
  say:SetWidth(W - 48)
  say:SetText(L["Which stats matter most to you, and the weapon types you actually use. Upgrades and quest rewards follow this."])
  local G = Q.Gear
  label(p, L["Stat priority (click to pick, right-click to clear)"], 24, -84)
  local opts = G.STAT_ORDER
  local rows = {}
  local function prio()
    if type(pr().statPrio) ~= "table" then pr().statPrio = {} end
    return pr().statPrio
  end
  local function refresh()
    local pl = prio()
    for i, b in ipairs(rows) do
      local k = pl[i]
      b:SetText(("%d.  %s  v"):format(i, k and L[G.STAT_NAMES[k] or k] or "-"))
    end
  end
  -- the drop-down: every stat not already higher up the list, plus "(none)"
  local menu
  local menuBtns = {}
  local function openMenu(i, anchor)
    if not menu then
      menu = CreateFrame("Frame", "QuesticusStatMenu", p)
      menu:SetFrameStrata("FULLSCREEN_DIALOG")
      menu:SetClampedToScreen(true)
      menu:EnableMouse(true)
      T.RFill(menu, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
      T.Border(menu, T.c.line, 6)
      local away = 0
      menu:SetScript("OnUpdate", function(self, el)
        if self:IsMouseOver() or (self.anchor and self.anchor:IsMouseOver()) then away = 0 return end
        away = away + el
        if away > 1.5 then self:Hide() end
      end)
      if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusStatMenu") end
      Q.T.OneMenu(_G["QuesticusStatMenu"])
    end
    local pl = prio()
    if i > #pl + 1 then i = #pl + 1 end
    local items = { { nil, L["(none)"] } }
    for _, k in ipairs(opts) do
      local used = false
      for j = 1, #pl do if j ~= i and pl[j] == k then used = true end end
      if not used then items[#items + 1] = { k, L[G.STAT_NAMES[k] or k] } end
    end
    local cols = #items > 12 and 2 or 1
    local per = math.ceil(#items / cols)
    for n, it in ipairs(items) do
      local b = menuBtns[n]
      if not b then b = T.Button(menu, "", 150, 20); menuBtns[n] = b end
      local col, row = math.floor((n - 1) / per), (n - 1) % per
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 6 + col * 154, -6 - row * 22)
      b:SetText((pl[i] == it[1] and "> " or "") .. it[2])
      b:SetScript("OnClick", function()
        if it[1] then pl[i] = it[1] else table.remove(pl, i) end
        menu:Hide()
        refresh()
      end)
      b:Show()
    end
    for n = #items + 1, #menuBtns do menuBtns[n]:Hide() end
    menu:SetSize(12 + cols * 154 - 4, 12 + per * 22 - 2)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu.anchor = anchor
    menu:Show()
    if menu.Raise then menu:Raise() end
    return items
  end
  p.OpenStatMenu = openMenu
  for i = 1, 5 do
    local b = T.Button(p, "", 200, 24)
    b:SetPoint("TOPLEFT", 24, -104 - (i - 1) * 28)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnClick", function(self, btn)
      if btn == "RightButton" then
        table.remove(prio(), i)
        if menu then menu:Hide() end
        refresh()
      elseif menu and menu:IsShown() and menu.anchor == self then
        menu:Hide()
      else
        openMenu(i, self)
      end
    end)
    rows[i] = b
  end
  local hint = T.Text(p, 11, T.c.dim)
  hint:SetPoint("TOPLEFT", 240, -108)
  hint:SetWidth(W - 270)
  hint:SetText(L["Empty = Questicus uses the usual weights for your spec. Your 1st stat counts most; stats you leave out count a bit less."])
  label(p, L["Weapon types I use (untick the ones you never want)"], 24, -256)
  local checks = {}
  for i, sub in ipairs(G.ClassWeapons()) do
    local c = T.Check(p, G.WEAPON_NAMES[sub] or (L["Type "] .. sub), function()
      local w = pr().weapons
      return type(w) ~= "table" or not next(w) or w[sub] == true
    end, function(v)
      local w = pr().weapons
      if type(w) ~= "table" or not next(w) then
        w = {}
        for _, x in ipairs(G.ClassWeapons()) do w[x] = true end
        pr().weapons = w
      end
      w[sub] = v or nil
      if not next(w) then pr().weapons = nil end
    end)
    c:SetPoint("TOPLEFT", 24 + ((i - 1) % 3) * 205, -276 - math.floor((i - 1) / 3) * 26)
    c:SetWidth(200)
    checks[#checks + 1] = c
  end
  function p:Refresh()
    refresh()
    for _, c in ipairs(checks) do c:Refresh() end
  end
end

local win
function SW.Show()
  if not win then
    win = T.Window("QuesticusStatPick", W, H, "Stats and weapons", nil)
    win:SetFrameStrata("DIALOG")
    win:SetPoint("CENTER")
    pageStats(win)
    win:SetScript("OnHide", function() Q:Send("QC_PREFS_CHANGED") end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusStatPick") end
  end
  win:Refresh()
  win:Show()
  if win.Raise then win:Raise() end
end
