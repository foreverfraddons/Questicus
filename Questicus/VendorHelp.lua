-- At a vendor who sells something of your buying trip (user 2026-12-25: "when a user is guided to a vendor to buy something, help them the same way
-- alt order does, by popping up a small window with a button to buy the exact amount you need and highlighting the item, show total cost and if
-- the user has enough for the purchase"). After AltOrders' Vendor.lua / Post.lua, his own addon. It buys on your click only, and never more than
-- the window says. The glow finds the item's button by the number the game gives it, so it works in EllesmereUI's vendor lists too.
-- The same for what a quest in your log wants bought (user 2027-01-02: "when you have a quest route you to a vendor like this it should do the
-- same thing we do for crafting"): V.Wants.
local Q = Questicus
local L = Q.L
local T, D, PG, BT = Q.T, Q.Data, Q.ProfGuide, Q.BuyTrip
local V = {}
Q.VendorHelp = V
local floor, ceil, max, min, sin = math.floor, math.ceil, math.max, math.min, math.sin
local W = 250
local at                                 -- a vendor is open: { npc }
local offer                              -- what he has for you: { { item, e = on the trip, q = for quests, need, n, parts = { { slot, lot, price, n } }, cost, stock } }
-- its page may be turned to: just after the vendor opened, or our button bought something: { t, not = that one }. Never at another time:
-- a page that turns under your mouse sells you the wrong thing
local may
local lock = 0                           -- the button changed to another item: not yet (a quick click was meant for the one before)
local coming = {}                        -- [item] = { n, t, have = in the bags before, when it isn't on the trip }: bought, not in the bags yet
local shut, glow, tip, watch, was, done, note
local since, sentAt = 0, 0               -- when the vendor opened, when we last bought
local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end
local function safe(f, ...) if not f then return nil end local ok, v = pcall(f, ...); if ok and not Q.Secret(v) then return v end end

local function open() local f = _G.MerchantFrame; return f and f.IsVisible and f:IsVisible() and f end
-- AltOrders shows its own: never two
local function other() local f = _G.AltOrdersVendorTip; return f ~= nil and f.IsShown ~= nil and f:IsShown() == true end

local function info(i)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local ok, t = pcall(C_MerchantFrame.GetItemInfo, i)
    if ok and type(t) == "table" then
      return num(t.price), num(t.stackCount), num(t.numAvailable), Q.Secret(t.hasExtendedCost) or t.hasExtendedCost, Q.Secret(t.isPurchasable) or t.isPurchasable ~= false
    end
  end
end
-- What the quests in your log still want bought: [item] = { n = still to buy, need = in all (nil: nobody knows), id, more = other quests }.
-- Only what the guide sends you to a vendor for, and what the bags hold is there already (a quest doesn't count what's in the bank).
function V.Wants()
  local P, QS, QN = Q.Planner, Q.Quests, Q.QuestNeeds
  local out, all = {}, {}
  if Q.CollectOnly and Q.CollectOnly() then return out end
  local function add(id, item, n, need)
    local q = out[item]
    if not q then out[item] = { n = n, need = need, id = id, more = 0 }
    else
      if not (q.need and need) then q.n, q.need = max(q.n, n), nil end
      q.more = q.more + 1
    end
  end
  local ids = {}
  for id, e in pairs(QS.log) do if not e.complete and not Q.char.skipped[id] then ids[#ids + 1] = id end end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local m = P.Meta(id)
    local open, byLine
    for li, l in ipairs(m and m.lines or {}) do
      local item = l.vendor and l.key and l.key:sub(1, 1) == "i" and tonumber(l.key:sub(2))
      if item then
        if not open then open, byLine = P.OpenLines(id, m, true, true), (P.MatchObjectives(id, m)) end
        local have = P.ItemCount(item)
        -- (wanted by several: what you have is there only once, also when it's enough for one of them)
        local num = not l.part and byLine[li] and tonumber(byLine[li].numRequired)
        -- (handed over or used up, and the log still counts it: that's not wanted again)
        if num then num = num - max(0, (tonumber(byLine[li].numFulfilled) or 0) - have) end
        if num then local a = all[item] or { 0, 0 }; a[1], a[2] = a[1] + num, a[2] + 1; all[item] = a end
        if not open[li] then -- (enough of it)
        elseif l.part then
          -- (one is put together with the others. Of more than one wanted, or not said for what: nobody knows how many it takes)
          local one = l.forItem
          for lj, lo in ipairs(m.lines) do
            local o = one and lo.key == "i" .. l.forItem and byLine[lj]
            if o and (tonumber(o.numRequired) or 1) > 1 then one = nil end
          end
          if one then add(id, item, 1, 1) elseif l.forItem then add(id, item, 1) end
        else
          local o = byLine[li]
          local need = o and tonumber(o.numRequired)
          if need then
            local n = need - max(have, tonumber(o.numFulfilled) or 0)
            if n > 0 then add(id, item, n, need) end
          elseif have == 0 then add(id, item, 1) end
        end
      end
    end
    for _, x in ipairs(QN and QN.ToBuy(id) or {}) do add(id, x.item, x.left, x.need) end
  end
  for item, q in pairs(out) do
    local a = all[item]
    if q.need and a and a[2] > 1 then q.need = a[1]; q.n = max(q.n, a[1] - P.ItemCount(item)) end
  end
  return out
end
-- what this vendor has of what you still need, as it stands in his list
function V.List()
  local out, by = {}, {}
  if not at then return out end
  local t = GetTime()
  local wants = V.Wants()
  for i = 1, num(safe(GetMerchantNumItems)) or 0 do
    local id = num(safe(GetMerchantItemID, i))
    local e = id and BT.Find(id)
    local q = id and wants[id]
    if e or q then
      local price, lot, left, ext, can = info(i)
      if price and not ext and can then
        local o = by[id]
        if not o then
          local c = coming[id]
          if c and t - c.t > 10 then coming[id] = nil; c = nil end
          local way = c and c.n or 0
          -- (not on the trip: the bags say what came)
          if c and c.have then
            way = c.n - max(0, Q.Planner.ItemCount(id) - c.have)
            if way <= 0 then coming[id], way = nil, 0 end
          end
          o = { item = id, e = e, q = q, need = (e and e.n or 0) + (q and q.n or 0) - way, n = 0, parts = {}, cost = 0, slot = i }
          by[id] = o
          out[#out + 1] = o
        end
        lot = max(1, lot or 1)
        local want = o.need - o.n
        if want > 0 then
          local n = ceil(want / lot) * lot
          -- (it can stand there twice; a few in stock: only those)
          if left and left >= 0 then n = min(n, floor(left / lot) * lot); o.stock = (o.stock or 0) + left end
          if n > 0 then
            o.parts[#o.parts + 1] = { slot = i, lot = lot, price = price, n = n }
            o.n, o.cost = o.n + n, o.cost + price * n / lot
          end
        end
      end
    end
  end
  local l = {}
  for _, o in ipairs(out) do
    if o.n > 0 then o.slot = o.parts[1].slot; l[#l + 1] = o
    -- (he had some and they're gone)
    elseif o.e and o.need > 0 and o.stock then BT.SoldOut(o.item, at.npc) end
  end
  return l
end
-- how many of it that money buys: number, cost
function V.Afford(o, money)
  local n, cost = 0, 0
  for _, p in ipairs(o.parts) do
    local lots = p.n / p.lot
    if p.price > 0 then lots = min(lots, floor((money - cost) / p.price)) end
    if lots > 0 then n, cost = n + lots * p.lot, cost + lots * p.price end
  end
  return n, cost
end
-- most = as many as the window said
function V.Buy(item, most)
  local o
  for _, x in ipairs(V.List()) do if x.item == item then o = x end end
  if not o then return 0 end
  local n = min((V.Afford(o, BT.Purse())), most)
  local sent = 0
  for _, p in ipairs(o.parts) do
    local want = min(floor((n - sent) / p.lot) * p.lot, p.n)
    if want > 0 and num(safe(GetMerchantItemID, p.slot)) == item then
      local size = max(p.lot, floor(max(1, num(safe(GetMerchantItemMaxStack, p.slot)) or p.lot) / p.lot) * p.lot)
      while want > 0 do
        local k = min(want, size)
        -- (known to be on its way before the game answers)
        local c = coming[item]
        if c then c.n, c.t = c.n + k, GetTime() else coming[item] = { n = k, t = GetTime(), have = not o.e and Q.Planner.ItemCount(item) or nil } end
        sentAt = GetTime()
        BuyMerchantItem(p.slot, k)
        want, sent = want - k, sent + k
      end
    end
  end
  return sent
end

-- the vendor's own pages: the one it's on
local function turn(slot)
  local f = open()
  if not f or (f.selectedTab or 1) ~= 1 or type(f.page) ~= "number" or type(MerchantFrame_Update) ~= "function" then return end
  -- (with a gamepad the window belongs to the game's own controls)
  if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return end
  local page = ceil(slot / (MERCHANT_ITEMS_PER_PAGE or 10))
  if f.page == page then return end
  f.page = page
  pcall(MerchantFrame_Update)
end
-- the item's place in the window, when it can be seen: its tile, the button in it
local NAMES = { "MerchantItem", "EUI_MerchantPage", "EUI_MerchantItem" }
local function tile(o)
  local f = open()
  if not f or (f.selectedTab or 1) ~= 1 then return end
  local l, b, w, h = f:GetRect()
  for _, n in ipairs(NAMES) do
    for i = 1, 200 do
      local t = _G[n .. i]
      if not t then break end
      local k = t.ItemButton or _G[n .. i .. "ItemButton"]
      if k and k:IsVisible() and k:GetID() == o.slot and num(safe(GetMerchantItemID, o.slot)) == o.item then
        -- (in a list that scrolls: inside the window)
        local x, y = k:GetCenter()
        if not x or not l then return end
        local q = (k:GetEffectiveScale() or 1) / (f:GetEffectiveScale() or 1)
        x, y = x * q, y * q
        if x > l and x < l + w and y > b + 20 and y < b + h - 20 then return t, k end
        return
      end
    end
  end
end
-- the strata over a window's own: a window that was clicked is lifted over everything in its strata
local OVER = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN", FULLSCREEN = "FULLSCREEN_DIALOG" }
local function over(f) return OVER[f:GetFrameStrata() or "MEDIUM"] or "FULLSCREEN_DIALOG" end
-- how far the vendor's window reaches to the right, with what hangs on its side (EllesmereUI's tabs, KeepOrToss' button)
local function reach(f)
  local u = UIParent:GetEffectiveScale() or 1
  local function sides(c)
    local l, r = num(c:GetLeft()), num(c:GetRight())
    if not l or not r then return end
    local k = (c:GetEffectiveScale() or 1) / u
    return l * k, r * k
  end
  local x0, x1 = sides(f)
  if not x0 then return end
  local far = x1
  local function more(c)
    if not c or (c.IsForbidden and c:IsForbidden()) or not c:IsVisible() then return end
    local l, r = sides(c)
    if l and r > far and l >= x1 - 12 and l < far + 60 then far = r end
  end
  for _, c in ipairs({ f:GetChildren() }) do more(c) end
  more(_G.KeepOrTossMakeRoom)
  return far
end

-- what it's for: the trip's reason, the quest
local function purpose(o)
  local a, b = o.e and BT.For(o.e)
  if o.q then
    b = L("For the quest %s", (Q.Quests:Info(o.q.id) or {}).title or (Q.Quests.log[o.q.id] or {}).title or "?")
    if o.q.more > 0 then b = b .. " " .. L("and %d more", o.q.more) end
  end
  return a and b and a .. "\n" .. b or a or b
end
local click
-- you said yes to that many for that much
local function buy(item, most, cost)
  if not at or not open() or GetTime() < lock then return end
  local o
  for _, x in ipairs(V.List()) do if x.item == item then o = x end end
  -- (something changed meanwhile: asked again with the new numbers, or nothing to buy any more)
  local n, c = 0, 0
  if o then n, c = V.Afford(o, BT.Purse()) end
  if n ~= most or c ~= cost then
    V.Refresh()
    if tip and tip:IsShown() and tip.o and tip.o.item == item then click() end
    return
  end
  lock = GetTime() + 0.7
  may = { t = GetTime(), old = item }
  V.Buy(item, most)
  V.Refresh()
  -- (the game may refuse without a word: then it can be bought again)
  Q.After(10.5, function() if at then V.Refresh() end end)
end
click = function()
  local o = tip and tip.o
  if not o or not tip.most or tip.most < 1 or GetTime() < lock then return end
  local most, cost = V.Afford(o, BT.Purse())
  if most < 1 then return end
  local note
  if most < o.need then note = L("You need %d.", o.need) elseif most > o.need and o.parts[1] then note = L("You need %d, sold %d at a time.", o.need, o.parts[#o.parts].lot) end
  BT.Sure({ item = o.item, n = most, cost = cost, why = purpose(o), note = note, paid = true, yes = function() buy(o.item, most, cost) end })
end
local function paintGo(hover)
  local g, c = tip.go, T.c
  if g.main then
    local a = c.accent
    local k = hover and 1.1 or 1
    g.bg:SetVertexColor(min(1, a[1] * k), min(1, a[2] * k), min(1, a[3] * k), 1)
    g.label:SetTextColor(c.bg[1] * 0.8, c.bg[2] * 0.8, c.bg[3] * 0.8, 1)
    g.label:SetShadowColor(0, 0, 0, 0)
    T.SetBorderColor(g, a[1], a[2], a[3], 1)
  else
    local f, k = c.bg2, tip.most and tip.most > 0 and c.gold or c.dim
    g.bg:SetVertexColor(f[1], f[2], f[3], 1)
    g.label:SetTextColor(k[1], k[2], k[3], 1)
    g.label:SetShadowColor(0, 0, 0, 0.8)
    local e = hover and tip.most and tip.most > 0 and c.accent or c.line
    T.SetBorderColor(g, e[1], e[2], e[3], 1)
  end
end
local function build()
  glow = CreateFrame("Frame", nil, UIParent)
  glow:EnableMouse(false)
  glow.halo = glow:CreateTexture(nil, "BACKGROUND")
  glow.halo:SetTexture(Q.MEDIA .. "glow")
  glow.halo:SetPoint("TOPLEFT", -12, 12); glow.halo:SetPoint("BOTTOMRIGHT", 12, -12)
  glow.line = {}
  for i = 1, 4 do glow.line[i] = glow:CreateTexture(nil, "OVERLAY") end
  glow.line[1]:SetPoint("TOPLEFT"); glow.line[1]:SetPoint("TOPRIGHT"); glow.line[1]:SetHeight(2)
  glow.line[2]:SetPoint("BOTTOMLEFT"); glow.line[2]:SetPoint("BOTTOMRIGHT"); glow.line[2]:SetHeight(2)
  glow.line[3]:SetPoint("TOPLEFT"); glow.line[3]:SetPoint("BOTTOMLEFT"); glow.line[3]:SetWidth(2)
  glow.line[4]:SetPoint("TOPRIGHT"); glow.line[4]:SetPoint("BOTTOMRIGHT"); glow.line[4]:SetWidth(2)
  glow:Hide()
  tip = CreateFrame("Frame", "QuesticusVendorTip", UIParent)
  tip:SetSize(W, 180)
  tip:SetFrameStrata("DIALOG")
  tip:SetClampedToScreen(true)
  tip:EnableMouse(true)
  T.RFill(tip, T.c.bg, 6)
  T.Border(tip, T.c.accent, 6)
  tip.icon = tip:CreateTexture(nil, "ARTWORK"); tip.icon:SetSize(32, 32); tip.icon:SetPoint("TOPLEFT", 12, -12)
  tip.title = T.Text(tip, 14, T.c.accent); tip.title:SetPoint("TOPLEFT", 52, -11); tip.title:SetWidth(W - 80)
  tip.why = T.Text(tip, 12, T.c.dim); tip.why:SetPoint("TOPLEFT", tip.title, "BOTTOMLEFT", 0, -3); tip.why:SetWidth(W - 64)
  tip.rows = {}
  for i = 1, 4 do
    local r = { T.Text(tip, 12, T.c.dim), T.Text(tip, 12, T.c.text) }
    r[1]:SetWordWrap(false); r[1]:SetWidth(W - 100)
    r[2]:SetJustifyH("RIGHT"); r[2]:SetWordWrap(false)
    tip.rows[i] = r
  end
  tip.go = T.Button(tip, "Buy", W - 24, 28)
  tip.go.label:SetFont(T.FONT, 13, "")
  tip.go:SetScript("OnEnter", function() paintGo(true) end)
  tip.go:SetScript("OnLeave", function() paintGo(false) end)
  tip.go:SetScript("OnClick", click)
  tip.next = T.Text(tip, 12, T.c.dim); tip.next:SetWidth(W - 24)
  tip.x = T.Button(tip, "x", 18, 18); tip.x:SetPoint("TOPRIGHT", -7, -7)
  tip.x:SetScript("OnClick", function() shut = true; V.Draw() end)
  tip:Hide()
end
local function high(fs) local h = num(fs:GetStringHeight()) or 0; return max(13, h) end
local function name(item) return D:Name("i" .. item) end
-- the reason, and what is special here, in a line or two
local function reason(o, seen)
  local e, t = o.e, {}
  local why = purpose(o)
  local got, all = 0, 0
  if e then got, all = min((e.need or e.n) - e.n, PG.Have(o.item)), e.need
  elseif o.q.need then got, all = o.q.need - o.q.n, o.q.need end
  -- (for both: two counts that don't add up to one)
  if e and o.q then got = 0 end
  local recipe = BT.IsRecipe(o.item)
  if recipe then t[1] = name(o.item)
  elseif got > 0 then t[1] = L("You have %d of %d.", got, all) .. (why and " " .. why or "")
  else t[1] = why end
  if o.n < o.need then t[#t + 1] = L("You need %d, only %d in stock.", o.need, o.n)
  elseif o.n > o.need then t[#t + 1] = L("You need %d, sold %d at a time.", o.need, o.parts[#o.parts].lot)
  elseif o.stock then t[#t + 1] = L("Only %d in stock.", o.stock) end
  if not seen then t[#t + 1] = L["It's on another page of the vendor's list."] end
  return table.concat(t, "\n")
end
local function fill(o, seen)
  tip.o = o
  local c = T.c
  local p = c.bg
  local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(o.item) or "Interface\\Icons\\INV_Misc_QuestionMark"
  T.Pic(tip.icon, icon, 32, true)
  local y
  if o.done then
    -- (a recipe you just got: it still wants to be read)
    tip.title:SetText(name(o.item))
    tip.why:SetText(L["The recipe is in your bags: use it to learn it."])
    for _, r in ipairs(tip.rows) do r[1]:Hide(); r[2]:Hide() end
    tip.go:Hide(); tip.next:Hide(); tip.most = nil
    tip:SetHeight(max(56, 11 + high(tip.title) + 3 + high(tip.why) + 12))
    return
  end
  tip.title:SetText(BT.IsRecipe(o.item) and L["Buy the recipe"] or L("Buy %d %s", o.n, name(o.item)))
  tip.why:SetText(reason(o, seen))
  y = max(52, 11 + high(tip.title) + 3 + high(tip.why) + 10)
  local money = BT.Purse()
  local ok = money >= o.cost
  local one = o.parts[1]
  local tone = ok and c.good or c.bad
  local rows = {
    { one.lot > 1 and L("%d cost", one.lot) or L["One costs"], BT.Money(one.price) },
    { L("Total for %d", o.n), BT.Money(o.cost) },
    { L["You have"], BT.Money(money) },
    { ok and L["Enough, left after"] or L["Not enough, missing"], BT.Money(math.abs(money - o.cost)), tone },
  }
  for i, r in ipairs(tip.rows) do
    local v = rows[i]
    r[1]:ClearAllPoints(); r[2]:ClearAllPoints()
    r[1]:SetPoint("TOPLEFT", 12, -y); r[2]:SetPoint("TOPRIGHT", -12, -y)
    r[1]:SetText(v[1]); r[2]:SetText(v[2])
    local a, b = v[3] or c.dim, v[3] or c.text
    r[1]:SetTextColor(a[1], a[2], a[3]); r[2]:SetTextColor(b[1], b[2], b[3])
    r[1]:Show(); r[2]:Show()
    y = y + 17
  end
  y = y + 6
  local n, cost = o.n, o.cost
  if not ok then n, cost = V.Afford(o, money) end
  tip.most = n
  tip.go.main = ok
  tip.go.label:SetText(ok and L("Buy %d for %s", n, BT.Money(cost)) or n > 0 and L("Buy %d for now, %s", n, BT.Money(cost)) or L["Not enough money"])
  -- (long words, much money: smaller letters)
  tip.go.label:SetWidth(0)
  for size = 13, 9, -1 do
    tip.go.label:SetFont(T.FONT, size, "")
    local w = num(tip.go.label:GetStringWidth())
    if not w or w <= W - 34 then break end
  end
  tip.go:SetEnabled(n > 0 and GetTime() >= lock)
  tip.go:ClearAllPoints(); tip.go:SetPoint("TOPLEFT", 12, -y)
  paintGo(false)
  tip.go:Show()
  y = y + 28
  local more
  if note and note[2] > GetTime() then more = note[1]
  else for _, x in ipairs(offer) do if x ~= o and not more then more = L("Then here: %d %s", x.n, name(x.item)) end end end
  tip.next:SetShown(more ~= nil)
  if more then
    tip.next:SetText(more)
    tip.next:ClearAllPoints(); tip.next:SetPoint("TOPLEFT", 12, -y - 8)
    y = y + 8 + high(tip.next)
  end
  tip:SetHeight(y + 12)
end
-- beside the window, as high as the item; where there's no room, on the window's left; else under (or over) the item
local function put(t, far)
  local f = open()
  if not f then return end
  tip:ClearAllPoints()
  local u = UIParent
  local a = t or f
  local l, b, _, h = a:GetRect()
  if not (l and far) then tip:SetPoint("TOPLEFT", f, "TOPRIGHT", 8, -60) return end
  local k = (a:GetEffectiveScale() or 1) / (u:GetEffectiveScale() or 1)
  local y = t and (b + h / 2) * k or (b + h) * k - 60 - tip:GetHeight() / 2
  local wide = tip:GetWidth() + 14
  local left = (f:GetLeft() or 0) * (f:GetEffectiveScale() or 1) / (u:GetEffectiveScale() or 1)
  if far + wide <= (u:GetWidth() or 0) then tip:SetPoint("LEFT", u, "BOTTOMLEFT", far + 8, y)
  elseif left - wide >= 0 then tip:SetPoint("RIGHT", u, "BOTTOMLEFT", left - 8, y)
  elseif b * k - tip:GetHeight() - 8 > 0 then tip:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -8)
  else tip:SetPoint("BOTTOMLEFT", a, "TOPLEFT", 0, 8) end
end
local function hide() was = nil; if glow then glow:Hide(); tip:Hide() end end
function V.Draw()
  local f = open()
  if shut or not at or not f or (f.selectedTab or 1) ~= 1 or other() then hide() return end
  if done and GetTime() > done.t then done = nil end
  local o, t, k
  -- the one you can see comes first; of several the one furthest up
  for _, x in ipairs(offer or {}) do t, k = tile(x); if t then o = x break end end
  o = o or offer and offer[1] or done
  if not o then hide() return end
  if not glow then build() end
  local far = reach(f)
  -- (the window moved, or something opened beside it: ours goes along)
  local y = num((t or f):GetTop())
  if tip:IsShown() and tip.o and tip.o.item ~= o.item then lock = max(lock, GetTime() + 0.7) end
  local key = table.concat({ GetTime() < lock and "-" or "", over(k or f), o.item, o.done and "done" or o.n, o.need or 0, o.cost or 0, o.stock or "", #(offer or {}), t and tostring(t) or "-",
    BT.Purse(), note and note[2] > GetTime() and "!" or "", floor((far or 0) + 0.5), floor((y or 0) + 0.5) }, ":")
  if key ~= was then
    was = key
    tip:SetFrameStrata(over(k or f))
    fill(o, t ~= nil)
    put(t, far)
    tip:Show()
    if t then
      local g = T.c.gold
      glow.halo:SetVertexColor(g[1], g[2], g[3], 0.55)
      for _, x in ipairs(glow.line) do x:SetColorTexture(g[1], g[2], g[3], 1) end
      glow:ClearAllPoints()
      glow:SetPoint("TOPLEFT", t, "TOPLEFT", -3, 3); glow:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 3, -3)
      glow:SetFrameStrata(over(k)); glow:SetFrameLevel(10)
      glow:Show()
    else glow:Hide() end
  end
end
-- what to buy, worked out again
function V.Refresh()
  if not at or not D:Ready() or not D.db then offer = nil; hide() return end
  offer = V.List()
  was = nil
  if watch then watch:SetShown(BT.Active() or done ~= nil or #offer > 0) end
  -- (asked, and meanwhile it isn't wanted any more - the quest given up: the question goes)
  local ask = BT.Asked()
  if ask and ask.paid and ask.item and (num(safe(GetMerchantNumItems)) or 0) > 0 then
    local still
    for _, x in ipairs(offer) do still = still or x.item == ask.item end
    if not still then BT.NotSure() end
  end
  local o = offer[1]
  local f = open()
  -- (the buyback page isn't the time for it; nor is a purchase you're just splitting, or while AltOrders is at it)
  if may and f and (f.selectedTab or 1) ~= 1 then may.t = GetTime() end
  if may and GetTime() - may.t > 4 then may = nil end
  local split = _G.StackSplitFrame
  if o and may and o.item ~= may.old and not shut and f and (f.selectedTab or 1) == 1 and not (split and split:IsShown()) and not other() then
    may = nil
    local here
    for _, x in ipairs(offer) do if tile(x) then here = true end end
    if not here then turn(o.slot) end
  end
  V.Draw()
end
-- the guide sent you here for something he doesn't have: the next one who does
local function missing(npc)
  if not at or at.npc ~= npc or not npc or (num(safe(GetMerchantNumItems)) or 0) < 1 then return end
  -- (only when his whole list is shown)
  local filter = safe(GetMerchantFilter)
  if filter ~= nil and filter ~= LE_LOOT_FILTER_ALL and filter ~= LE_LOOT_FILTER_CLASS then return end
  local has = {}
  for i = 1, num(safe(GetMerchantNumItems)) or 0 do
    local id = num(safe(GetMerchantItemID, i))
    -- (not all of it is there yet)
    if not id then return end
    local _, _, _, ext, can = info(i)
    has[id] = has[id] or (not ext and can) or false
  end
  local gone = {}
  for _, s in ipairs(BT.stops) do if s.npc == npc and not s.wait then for _, e in ipairs(s.items) do if not has[e.item] then gone[#gone + 1] = e.item end end end end
  for _, item in ipairs(gone) do BT.SoldOut(item, npc) end
end
local function start()
  if not D:Ready() or not D.db then return end
  local _, id = Q.ParseGUID(Q.UnitGUID("npc"))
  if at and at.npc == id then return end
  at = { npc = id }
  for _, s in ipairs(BT.stops) do if s.npc == id and id then at.stop = true end end
  BT.at = id
  shut, lock, done, note, may = nil, 0, nil, nil, { t = GetTime() }
  since = GetTime()
  if not watch then
    watch = CreateFrame("Frame")
    local t, all = 0, 0
    -- (pages turned, lists scrolled or sorted: nobody tells, so it looks, five times a second while a vendor is open)
    watch:SetScript("OnUpdate", function(_, dt)
      t, all = t + dt, all + dt
      if glow and glow:IsShown() then glow:SetAlpha(0.65 + 0.35 * sin(all * 4)) end
      if t > 0.2 then t = 0; V.Draw() end
    end)
  end
  if BT.Active() then watch:Show() else watch:Hide() end
  -- (after AltOrders had its turn)
  Q.After(0.25, function() if at then V.Refresh() end end)
  Q.After(1.5, function() missing(id) end)
end
local function stop()
  if not at then return end
  local npc, stop = at.npc, at.stop
  local ask = BT.Asked()
  if ask and ask.paid then BT.NotSure() end
  at, offer, done = nil, nil, nil
  BT.at = nil
  if watch then watch:Hide() end
  hide()
  BT.Left(npc, stop)
end
Q:On("MERCHANT_SHOW", start)
Q:On("MERCHANT_CLOSED", stop)
-- (this client doesn't always send the old events any more, only that you began or stopped dealing with a vendor)
local VENDOR = Enum and Enum.PlayerInteractionType and num(Enum.PlayerInteractionType.Merchant) or 5
Q:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(k) if num(k) == VENDOR then start() end end)
Q:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(k) if num(k) == VENDOR then stop() end end)
local function soon()
  if not at then return end
  Q.Throttle("vendorhelp", 0.15, function()
    if not at then return end
    V.Refresh()
    -- (his list came late, or something was put on the trip while he's open)
    if at and GetTime() - since > 1.5 then missing(at.npc) end
  end)
end
Q:On("MERCHANT_UPDATE", soon)
Q:On("MERCHANT_FILTER_ITEM_UPDATE", soon)
Q:On("PLAYER_MONEY", soon)
Q:On("QC_TRIP", soon)
Q:On("QC_QUESTS_CHANGED", soon)
Q:On("BAG_UPDATE_DELAYED", soon)
Q:On("QC_GOT", function(item, n)
  local c = coming[item]
  if c then c.n = c.n - n; if c.n <= 0 then coming[item] = nil end end
end)
Q:On("QC_BOUGHT", function(item)
  if not BT.IsRecipe(item) then return end
  Q:Print(name(item) .. ": " .. L["The recipe is in your bags: use it to learn it."])
  if at then done = { item = item, done = true, t = GetTime() + 8 } end
end)
-- refused: it can be bought again
Q:On("UI_ERROR_MESSAGE", function(_, text)
  if not at or GetTime() - sentAt > 3 or not next(coming) or Q.Secret(text) or type(text) ~= "string" then return end
  if text == ERR_INV_FULL or text == ERR_NOT_ENOUGH_MONEY or text == ERR_VENDOR_SOLD_OUT or text == ERR_ITEM_MAX_COUNT then
    wipe(coming)
    lock = max(lock, GetTime() + 0.7)
    note = { text, GetTime() + 4 }
    soon()
  end
end)
function V.Tip() return tip, glow, at end
