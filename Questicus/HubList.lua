-- EyeKneed's shopping list beside the big window (user 2026-12-22: "When hitting buy there needs to be more visual indicator its
-- being added to the shopping list, maybe show the list and highlight what was added"). The list itself is EyeKneed's
-- (EyeKneed.Shop); this only shows it: what a click just put there on top, glowing for a moment.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local HB = Q.Hub
local K = T.Kit
local max = math.max
local W = 262
local win, glow, glowAt = nil, {}, nil
local GLOW = 3                                      -- seconds

local function shop() local E = _G.EyeKneed; return type(E) == "table" and type(E.Shop) == "table" and E.Shop.List and E.Shop or nil end
local function entries()
  local S = shop()
  local ok, l = pcall(S and S.List or function() end)
  local out = {}
  for _, e in ipairs(ok and type(l) == "table" and l or {}) do if type(e) == "table" and type(e.item) == "number" then out[#out + 1] = e end end
  return out
end
local function left(e) return max(0, (tonumber(e.want) or 1) - (tonumber(e.got) or 0)) end
-- (an item can be on it in several versions, "of the Bear" and "of Healing": each is an entry of its own - e.suffix, EyeKneed 1.6.55)
local function keyOf(e) return e.suffix and e.item .. ":" .. tostring(e.suffix) or e.item end
-- what's still to buy on it now: { [item, or "item:version"] = how many you want }; nil without EyeKneed
function HB.ListNow()
  if not shop() then return nil end
  local out = {}
  for _, e in ipairs(entries()) do if left(e) > 0 then out[keyOf(e)] = tonumber(e.want) or 1 end end
  return out
end
-- how many of an item are still to buy on it; nil = it isn't on it
function HB.OnList(item)
  local n
  for _, e in ipairs(entries()) do if e.item == item then n = (n or 0) + left(e) end end
  return n
end
local function count() local n = 0; for _, e in ipairs(entries()) do if left(e) > 0 then n = n + 1 end end return n end
HB.ListCount = count

local function draw()
  if not (win and win:IsShown()) then return end
  local c, list = win.canvas, entries()
  local w = W - 24
  c:Begin()
  local now = GetTime and GetTime() or 0
  local hot = glowAt and now - glowAt < GLOW
  -- what was just added first, then what's still to buy, then what you have
  local order = {}
  for i, e in ipairs(list) do order[i] = { e = e, i = i, a = glow[keyOf(e)] and 1 or left(e) > 0 and 2 or 3 } end
  table.sort(order, function(a, b) if a.a ~= b.a then return a.a < b.a end if a.a == 1 then return a.i > b.i end return a.i < b.i end)
  win.lit = {}
  local y = 0
  if #order == 0 then
    local _, h = c:Text(0, 4, w, L["Nothing on it. Buy puts things here."], 12, "dim", { wrap = true }); y = h + 10
  end
  for _, o in ipairs(order) do
    local e = o.e
    local name, icon, q, there = K.ItemLook(e.item)
    if not there then win.wait = true end
    local n, new = left(e), glow[keyOf(e)]
    -- (a version: its own name and tooltip)
    local link
    if e.suffix then
      local S = shop()
      local ok, nm = pcall(S and S.NameOf or error, e)
      if ok and type(nm) == "string" and nm ~= "" then name = nm end
      local okL, lk = pcall(S and S.VersionLink or error, e.item, e.suffix)
      if okL and type(lk) == "string" then link = lk end
    end
    c:Card(0, y, w, 44, { item = e.item, link = link, line = new and "good" or nil })
    if new and hot then win.lit[#win.lit + 1] = c:Round(1, y + 1, w - 2, 42, "good", 0.45) end
    c:Icon(7, y + 7, 30, icon, q)
    c:Text(46, y + 7, w - 76, name, 12, n > 0 and q or "dim")
    c:Text(46, y + 24, w - 76, (n > 0 and L("%d of %d", (tonumber(e.want) or 1) - n, tonumber(e.want) or 1) or L["done"])
      .. (new and "  " .. Q.Color(T.HEX.good, type(new) == "number" and "+" .. new or L["it's here"]) or ""), 12, "dim")
    c:Button(w - 5, y + 11, 22, 22, "x", function() local S = shop(); if S and S.Remove then pcall(S.Remove, e.suffix and e or e.item) end glow[keyOf(e)] = nil; draw(); HB.Soon() end,
      { right = true, dim = true, tip = L["Take it off the list"] })
    y = y + 48
  end
  c:Finish(y)
  win.title:SetText(L("Shopping list (%d)", count()))
  -- what the rest costs, at the prices of the last look at the auction house (EyeKneed's own sum: the same as in its window)
  local S = shop()
  local ok, sum, at, miss = pcall(S and S.Total or function() end)
  local open = count() > 0 and ok and type(sum) == "number"
  win.total:SetShown(open); win.asof:SetShown(open)
  if open then
    miss = tonumber(miss) or 0
    -- (nothing on the list was up for sale: there is no price to date it by, but the scan has a date)
    at = at or Q.ProfGuide.LastScan()
    win.total:SetText(L("Total: %s", sum > 0 and Q.ProfGuide.Coin(sum) or "?"))
    win.asof:SetText((type(at) == "number" and L("as of %s", Q.ProfGuide.When(at)) or L["no auction house scan yet"]) .. (miss > 0 and "  -  " .. L("%d without a price", miss) or ""))
  end
end
local function place()
  local h = HB.Frame()
  win:ClearAllPoints()
  -- (on the right of the big window; on its left, else over its right edge, where the screen ends)
  local r, l, sw = h:GetRight(), h:GetLeft(), UIParent and UIParent:GetWidth()
  local s = (h:GetEffectiveScale() or 1) / (UIParent and UIParent:GetEffectiveScale() or 1)
  -- (attached to the guide: never on the side where that stands)
  local side = Q.Slide.home and Q.Slide.side
  -- (under or over a small thing: both its sides are free)
  if side ~= "left" and side ~= "right" then side = nil end
  if side == "left" then
    if type(l) == "number" and not Q.Secret(l) and l > W + 6 then win:SetPoint("TOPRIGHT", h, "TOPLEFT", -4, 0) else win:SetPoint("TOPRIGHT", h, "TOPRIGHT", -8, -30) end
    return
  end
  if type(r) == "number" and type(sw) == "number" and not Q.Secret(r) and (r + W + 6) * s > sw then
    if not side and type(l) == "number" and l > W + 6 then win:SetPoint("TOPRIGHT", h, "TOPLEFT", -4, 0) else win:SetPoint("TOPRIGHT", h, "TOPRIGHT", -8, -30) end
  else win:SetPoint("TOPLEFT", h, "TOPRIGHT", 4, 0) end
end
function HB.PlaceList() if win and win:IsShown() then place() end end
local function build()
  win = T.Window("QuesticusList", W, 420, "Shopping list", { locked = true })
  win:SetParent(HB.Frame())
  win:SetFrameStrata("HIGH")
  win.host = CreateFrame("Frame", nil, win)
  win.host:SetPoint("TOPLEFT", 12, -34); win.host:SetPoint("BOTTOMRIGHT", -12, 106)
  win.canvas = K.New(win.host, W - 24)
  win.canvas.scroll:SetAllPoints()
  win.total = T.Text(win, 14, T.c.gold); win.total:SetPoint("BOTTOMLEFT", 14, 82)
  win.asof = T.Text(win, 11, T.c.dim); win.asof:SetPoint("BOTTOMLEFT", 14, 67); win.asof:SetPoint("BOTTOMRIGHT", -12, 67)
  win.asof:SetJustifyH("LEFT"); win.asof:SetWordWrap(false)
  local function b(text, y, fn, tip)
    local x = T.Button(win, text, W - 24, 24)
    x:SetPoint("BOTTOMLEFT", 12, y)
    x.tip = tip
    x:SetScript("OnClick", function() GameTooltip:Hide(); fn() end)
  end
  b("Take me to an auction house", 36, function() local S = shop(); if S and S.GoToAuction then pcall(S.GoToAuction) end end, "EyeKneed leads you to the quickest one to reach. Its list opens there by itself.")
  b("Open it in EyeKneed", 8, function() local S = shop(); if S and S.Toggle then pcall(S.Toggle) end end, "Change how many you want, tick things off, search the auction house.")
  local acc = 0
  win:SetScript("OnUpdate", function(_, el)
    if glowAt then
      local t = (GetTime and GetTime() or 0) - glowAt
      local a = max(0, 1 - t / GLOW)
      for _, r in ipairs(win.lit or {}) do r:SetAlpha(a * (0.35 + 0.25 * math.abs(math.sin(t * 5)))) end
      if t >= GLOW then glowAt = nil; for _, r in ipairs(win.lit or {}) do r:Hide() end end
    end
    acc = acc + el
    if acc > 1 then acc = 0; if win.wait then win.wait = nil; draw() end end
  end)
  win:SetScript("OnHide", function() glow = {} end)
end
-- the materials of a recipe: { [item] = true }
function HB.MatsOf(spell)
  local rec, out = D.db and D.db.recipe and D.db.recipe[spell], {}
  for i in pairs(rec and type(rec.re) == "table" and rec.re or {}) do out[i] = true end
  return out
end
-- shows the list. before = ListNow() from before a click (what grew since then glows), or { [item] = true } to point at things;
-- item: this one too, changed or not - or { [item] = true }, the materials of what `name` says
function HB.ShowList(before, item, name)
  if not shop() or not HB.Shown() then return false end
  glow = {}
  local first
  for _, e in ipairs(entries()) do
    local key = keyOf(e)
    local was = before and before[key]
    if before and before[e.item] == true then glow[key] = true
    elseif before and left(e) > 0 and (was == nil or (tonumber(e.want) or 1) > was) then
      -- (pointing at one thing only: the others are no news)
      local one; for _, v in pairs(before) do if v == true then one = true end end
      if not one then glow[key] = (tonumber(e.want) or 1) - (was or 0); first = first or e end
    end
    if (e.item == item or type(item) == "table" and item[e.item]) and not glow[key] then glow[key] = true end
  end
  if not win then build() end
  glowAt = GetTime and GetTime() or 0
  place()
  win.canvas.scroll:SetVerticalScroll(0)
  win:Show()
  draw()
  local n = 0
  for _, v in pairs(glow) do if type(v) == "number" then n = n + 1 end end
  if n > 0 then
    HB.Say(n == 1 and L("%s x%d is on EyeKneed's shopping list.", (K.ItemLook(first.item)), glow[keyOf(first)]) or L("%d things put on EyeKneed's shopping list.", n))
    if PlaySound then pcall(PlaySound, 856) end
  elseif type(item) == "table" then HB.Say(L("%s: its materials are on EyeKneed's shopping list already.", name or "?"))
  elseif item then HB.Say(L("%s is on EyeKneed's shopping list already.", (K.ItemLook(item)))) end
  return true
end
function HB.FlipList() if win and win:IsShown() then win:Hide() else HB.ShowList() end end
HB.ListFrame = function() return win end
HB.DrawList = draw
-- a click on an item in the big window: when that puts something on the list, the list shows it
-- (x: an option of the lists by level, GearLevel.lua - with the source it's shown with)
function HB.Go(id, x)
  local before = HB.ListNow()
  local what
  if x then what = Q.GearLevel.Go(x) else what = Q.GearGuide.Go(id) end
  if what == "shop" then HB.ShowList(before, id)
  elseif what == "craft" then
    local mats
    for _, x in ipairs((Q.GearGuide.Item(id) or {}).src or {}) do if x[1] == "c" and not mats then mats = HB.MatsOf(x[3]) end end
    HB.ShowList(before, mats, Q.GearGuide.Name(id))
  end
  return what
end
Q:On("QC_READY", function()
  local E = _G.EyeKneed
  if type(E) == "table" and E.On and shop() then pcall(E.On, E, "IN_SHOP_CHANGED", function() if win and win:IsShown() then Q.Throttle("hublist", 0.1, draw) end HB.Soon(0.3) end) end
end)
