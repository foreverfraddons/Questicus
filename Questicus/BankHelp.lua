-- Things for your crafts that lie in your bank (user 2026-12-28: "a button to guide you to bank and take out the item for you, even without pressing a
-- button if you have a receipt in the list and you have something in the bank, when you open the bank if the item is truely there prompt user ...").
-- The Workbench leads to the nearest bank; when the bank is open and the things are really in it, a question with each of them, which recipe on the
-- list it is for and how many come out. Yes: exactly that many go into your bags.
-- The game doesn't let addons "use" things in a bag, so stacks are picked up and split, as the mouse would do it (AltOrders does it the same way).
local Q = Questicus
local L = Q.L
local T, D, PG, MC = Q.T, Q.Data, Q.ProfGuide, Q.MyCraft
local BH = {}
Q.BankHelp = BH
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local W, MOST = 460, 5                   -- the question's width, so many things at once (more: the mouse wheel)
local TICK = 0.35
local open, asked = false, false         -- the bank is open; you were asked on this visit
local win, job, way
local function now() return GetTime and GetTime() or 0 end
local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end

-- ------------------------------------------------------------------ bags and bank
local function index(k) local B = Enum and type(Enum.BagIndex) == "table" and Enum.BagIndex; local v = B and B[k]; return type(v) == "number" and v or nil end
-- the bank's own tabs (what the whole account shares isn't counted as yours); a client without tabs: the old bank and its bags
local function bankBags()
  local out = {}
  for i = 1, 12 do out[#out + 1] = index("CharacterBankTab_" .. i) end
  if #out == 0 then out = { -1, 6, 7, 8, 9, 10, 11 }; if not index("ReagentBag") then table.insert(out, 2, 5) end end
  return out
end
local function bags()
  local out = { 0, 1, 2, 3, 4 }
  out[#out + 1] = index("ReagentBag")
  return out
end
-- fn(bag, slot, item, how many, locked) for every stack; true ends it
local function each(list, fn)
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return end
  for _, b in ipairs(list) do
    local ok, slots = pcall(C.GetContainerNumSlots, b)
    for s = 1, ok and num(slots) or 0 do
      local ok2, i = pcall(C.GetContainerItemInfo, b, s)
      if ok2 and type(i) == "table" and num(i.itemID) then
        if fn(b, s, num(i.itemID), num(i.stackCount) or 1, not Q.Secret(i.isLocked) and i.isLocked == true) then return end
      end
    end
  end
end
local function count(list) local out = {}; each(list, function(_, _, it, n) out[it] = (out[it] or 0) + n end) return out end
local function most(item)
  local f = C_Item and C_Item.GetItemMaxStackSizeByID
  local ok, n = pcall(f or error, item)
  n = ok and num(n)
  if not n then local ok2, a = pcall(function() return (select(8, (C_Item and C_Item.GetItemInfo or GetItemInfo)(item))) end); n = ok2 and num(a) end
  -- (the game doesn't know the item yet: at least as many as the biggest stack you have of it)
  if (n or 1) <= 1 then
    n = 1
    for _, l in ipairs({ bags(), open and bankBags() or {} }) do each(l, function(_, _, it, k) if it == item then n = max(n, k) end end) end
  end
  return max(1, n)
end
-- an empty place in an ordinary bag (quivers and the like hold only their own things)
local function empty()
  local C = C_Container
  for b = 0, 4 do
    local ok, _, family = pcall(C.GetContainerNumFreeSlots or error, b)
    if not ok or (num(family) or 0) == 0 then
      local ok2, slots = pcall(C.GetContainerNumSlots, b)
      for s = 1, ok2 and num(slots) or 0 do if not C.GetContainerItemInfo(b, s) then return b, s end end
    end
  end
end
local function free()
  local n = 0
  for b = 0, 4 do
    local ok, k, family = pcall(C_Container and C_Container.GetContainerNumFreeSlots or error, b)
    if ok and (num(family) or 0) == 0 then n = n + (num(k) or 0) end
  end
  return n
end

-- ------------------------------------------------------------------ what your crafts need from the bank
function BH.Open() return open end
function BH.Busy() return job ~= nil end
-- { { item, n = to take out, bank, bags, need = in all, make = so many are made, by = { { s, n = recipe and how often, k = so many for it } } }, ... },
-- { [item] = n } still missing after that. With the bank open what is really in it counts, else what the game remembers of it
function BH.List(lines)
  if not Q.char or not D.db then return {}, {} end
  if not lines then lines = {}; for _, p in ipairs((MC.Lines())) do lines[#lines + 1] = p[1] end end
  local entries = {}
  -- (a recipe you don't have yet: its things can wait where they are)
  for _, e in ipairs(MC.Flat(lines)) do if PG.Known(e.s) or Q.ProfWheel.Kind(e.s, MC.Rec(e.s)) == "given" then entries[#entries + 1] = e end end
  if #entries == 0 then return {}, {} end
  local real = open and count(bankBags())
  local mine = open and count(bags())
  local inBags = mine and function(it) return mine[it] or 0 end or PG.InBags
  local inBank = real and function(it) return real[it] or 0 end or function(it) return max(0, PG.Have(it) - PG.InBags(it)) end
  -- (your bags do for all of it: nothing has to come out)
  local all = true
  for _, r in ipairs(MC.Plan(entries, inBags).ready) do all = all and r end
  if all then return {}, {} end
  local p = MC.Plan(entries, function(it) return inBags(it) + inBank(it) end, inBags)
  local out = {}
  for item, b in pairs(p.bank) do
    local o = { item = item, n = b.n, bank = inBank(item), bags = inBags(item), need = p.use[item] or b.n, make = p.make[item] or 0, by = {} }
    for _, x in ipairs(b.by) do local e = entries[x[1]]; o.by[#o.by + 1] = { s = e.s, n = e.n, k = x[2] } end
    out[#out + 1] = o
  end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.item < b.item end)
  return out, p.miss
end
-- what of it fits in your bags: o.fit = so many; returns the free places it takes, and how many there are. off = { [item] = true }: stays there
function BH.Room(list, off)
  local left, room = free(), {}
  each(bags(), function(_, _, it, n) room[it] = (room[it] or 0) + max(0, most(it) - n) end)
  local had, used = left, 0
  for _, o in ipairs(list) do
    local r, m = room[o.item] or 0, most(o.item)
    local want = ceil(max(0, o.n - r) / m)
    local got = min(want, left)
    o.fit = min(o.n, r + got * m)
    if not (off and off[o.item]) then left, used = left - got, used + got end
  end
  return used, had
end

-- ------------------------------------------------------------------ the way there
local spots, near, nearT
Q:On("QC_FACTION_CHANGED", function() spots, near = nil, nil end)
-- the nearest bank you can use: its place, the name of the area
function BH.Nearest()
  if near and now() - (nearT or 0) < 20 then return near.p, near.name end
  if not spots then
    spots = {}
    for _, p in ipairs(Q.Books and Q.Books.BankerPoints() or {}) do if p.x and p.i and not p.dungeon and D:MapPos(p) then spots[#spots + 1] = { p = p } end end
  end
  local e = Q.Planner.NearestOfList(spots)
  if not e then return nil end
  local m = D:MapPos(e.p)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  near, nearT = { p = e.p, name = info and not Q.Secret(info.name) and info.name or nil }, now()
  return near.p, near.name
end
function BH.Leading() local c = Q.Way and Q.Way.cur; return way ~= nil and type(c) == "table" and c.title == way end
function BH.Stop()
  if BH.Leading() then Q.Way.Next() end
  way = nil
  if Q.Hub then Q.Hub.Soon() end
end
function BH.Lead()
  near = nil
  local p = BH.Nearest()
  if not p then return false end
  local title = L("Bank: things for your crafts (%d)", #(BH.List()))
  if not (Q.GearGuide and Q.GearGuide.WayTo(p, title)) then return false end
  way = title
  if Q.Hub then Q.Hub.Soon() end
  return true
end
-- the Workbench's button: at the bank the question, else the way there
function BH.Go()
  if open then
    if not BH.Show(true) and Q.Hub then Q.Hub.Say(L["None of it is in this bank."]) end
  elseif BH.Leading() then BH.Stop()
  elseif not BH.Lead() and Q.Hub then Q.Hub.Say(L["No bank is known that you can use."]) end
end

-- ------------------------------------------------------------------ taking it out
local function bagCount(item) local n = 0; each(bags(), function(_, _, it, k) if it == item then n = n + k end end) return n end
local draw
-- a move is through: its stack in the bank is that much smaller; 2nd: still locked
local function arrived(m)
  local ok, i = pcall(C_Container.GetContainerItemInfo, m.b, m.s)
  if not ok then return false, false end
  if type(i) ~= "table" or num(i.itemID) ~= m.item then return true end
  return (num(i.stackCount) or 1) <= m.was - m.n, not Q.Secret(i.isLocked) and i.isLocked == true
end
local function finish(why)
  local j = job
  job = nil
  if not j then return end
  if j.held and CursorHasItem and CursorHasItem() then ClearCursor() end
  -- (one was still under way: it counts when it is in the bags)
  local w0 = j.moved and j.list[j.k]
  if w0 and bagCount(w0.item) >= j.moved.bags + j.moved.n then w0.done = w0.done + j.moved.n end
  local took, left = {}, 0
  for _, w in ipairs(j.list) do
    local n = min(w.n, w.done)
    if n > 0 then took[#took + 1] = { item = w.item, n = n } end
    if n < w.n then left = left + 1 end
  end
  MC.Forget()
  PG.Forget()
  if #(BH.List()) == 0 then BH.Stop() end
  if win and win:IsShown() then win.done = { took = took, left = left, why = why }; draw()
  elseif why then Q:Print(why) end
  if Q.Hub then Q.Hub.Soon() end
end
-- one move at a time: the game has to answer first
local function step()
  local j = job
  if not j then return end
  if not open then return finish(L["The bank was closed."]) end
  if CursorHasItem and CursorHasItem() then
    j.wait = (j.wait or 0) + 1
    if j.held then
      -- (ours: picked up a moment late, so it goes where it was meant to go; else back where it came from)
      local p = j.put
      j.put, j.held = nil, nil
      local ok, i = pcall(C_Container.GetContainerItemInfo, p and p.b or -99, p and p.s or 1)
      if p and ok and (i == nil or num(i.itemID) == p.item and not (not Q.Secret(i.isLocked) and i.isLocked) and (num(i.stackCount) or 1) + p.n <= p.cap) then
        pcall(C_Container.PickupContainerItem, p.b, p.s)
        j.moved = p.moved
        if CursorHasItem() then ClearCursor() end
      else ClearCursor() end
    elseif j.wait > 15 then return finish(L["Something on the mouse is in the way."]) end
    return
  end
  j.held, j.put = nil, nil
  local w = j.list[j.k]
  if not w then return finish(j.full and L["Your bags are full."] or nil) end
  -- (did the last move arrive? The place it came from tells: what you loot, use or craft meanwhile doesn't count)
  if j.moved then
    local m = j.moved
    local here, lock = arrived(m)
    if here then w.done, j.tries, j.moved = w.done + m.n, 0, nil
    elseif lock or now() - m.t < 3 then
      if now() - m.t > 15 then j.k, j.tries, j.moved = j.k + 1, 0, nil end
      return
    else j.tries, j.moved = j.tries + 1, nil end
  end
  local miss = w.n - w.done
  if miss <= 0 then j.k, j.tries = j.k + 1, 0 return end
  if j.tries > 4 then j.k, j.tries = j.k + 1, 0 return end
  -- where from: a stack of just that many, else the biggest
  local from, locked
  each(bankBags(), function(b, s, it, n, lock)
    if it ~= w.item then return end
    if lock then locked = true
    elseif not from or n == miss and from[3] ~= miss or from[3] ~= miss and n > from[3] then from = { b, s, n } end
  end)
  if locked then
    j.slow = (j.slow or 0) + 1
    if j.slow > 20 then j.k, j.slow = j.k + 1, nil end
    return
  end
  j.slow = nil
  if not from then j.k, j.tries = j.k + 1, 0 return end
  -- where to: a stack you carry with room on it, else an empty place
  local cap, to, busy = max(most(w.item), from[3]), nil, false
  each(bags(), function(b, s, it, n, lock)
    if it == w.item and n < cap then
      if lock then busy = true elseif not to then to = { b, s, cap - n } end
    end
  end)
  if busy then j.tries = j.tries + 1 return end
  local n = min(miss, from[3], to and to[3] or cap)
  if not to then
    local b, s = empty()
    if not b then j.full = true; j.k, j.tries = j.k + 1, 0 return end
    to = { b, s }
  end
  local C = C_Container
  local m = { b = from[1], s = from[2], item = w.item, was = from[3], n = n, bags = bagCount(w.item), t = now() }
  j.held, j.wait = true, 0
  if n < from[3] then pcall(C.SplitContainerItem, from[1], from[2], n) else pcall(C.PickupContainerItem, from[1], from[2]) end
  if CursorHasItem and not CursorHasItem() then j.put = { b = to[1], s = to[2], item = w.item, n = n, cap = cap, moved = m }; j.tries = j.tries + 1 return end
  pcall(C.PickupContainerItem, to[1], to[2])
  j.moved = m
end
local function tick() if job then step(); if job then Q.After(TICK, tick) end end end
-- list = { { item, n = so many out of the bank }, ... }
function BH.Take(list)
  if job or not open then return false end
  local C = C_Container
  if not (C and C.PickupContainerItem and C.SplitContainerItem and CursorHasItem and ClearCursor) then return false end
  local l = {}
  for _, o in ipairs(list) do if o.n > 0 then l[#l + 1] = { item = o.item, n = o.n, done = 0 } end end
  if #l == 0 then return false end
  job = { list = l, k = 1, tries = 0 }
  tick()
  return true
end

-- ------------------------------------------------------------------ the question
local function name(item) return D:Name("i" .. item) end
local function icon(item) return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or "Interface\\Icons\\INV_Misc_QuestionMark" end
local function text(p, size, color, just)
  local f = p:CreateFontString(nil, "OVERLAY")
  f:SetFont(T.FONT, size, ""); f:SetTextColor(color[1], color[2], color[3], 1); f:SetJustifyH(just or "LEFT")
  return f
end
local function high(f, least) local h = f:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and max(least or 12, ceil(h)) or least or 12 end
local function make()
  win = CreateFrame("Frame", "QuesticusBankAsk", UIParent)
  win:SetFrameStrata("DIALOG"); win:SetFrameLevel(150)
  win:SetSize(W, 300); win:SetPoint("CENTER", 0, 20)
  win:SetClampedToScreen(true); win:EnableMouse(true); win:SetMovable(true); win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(s) s:StartMoving() end)
  win:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.RFill(win, T.c.bg, 8); T.Border(win, T.c.accent, 8, 1)
  win.head = text(win, 17, T.c.accent); win.head:SetPoint("TOPLEFT", 16, -14); win.head:SetWidth(W - 32); win.head:SetWordWrap(true)
  win.sub = text(win, 13, T.c.text); win.sub:SetWidth(W - 32); win.sub:SetWordWrap(true)
  win.more = text(win, 12, T.c.accent, "CENTER"); win.more:SetWidth(W - 32); win.more:SetWordWrap(false)
  win.room = text(win, 12, T.c.dim); win.room:SetWidth(W - 32); win.room:SetWordWrap(true)
  win.after = text(win, 12, T.c.dim); win.after:SetWidth(W - 32); win.after:SetWordWrap(true)
  win.rows = {}
  win.yes = T.Button(win, "", 270, 34); win.yes:SetPoint("BOTTOMLEFT", 16, 16); win.yes.label:SetFont(T.FONT, 14, "")
  -- (the main one: with an edge in the accent colour)
  T.SetBorderColor(win.yes, T.c.accent[1], T.c.accent[2], T.c.accent[3], 1)
  win.yes:HookScript("OnLeave", function(b) T.SetBorderColor(b, T.c.accent[1], T.c.accent[2], T.c.accent[3], 1) end)
  win.no = T.Button(win, "", W - 32 - 278, 34); win.no:SetPoint("BOTTOMRIGHT", -16, 16); win.no.label:SetFont(T.FONT, 14, "")
  win.yes:SetScript("OnClick", function()
    if now() < (win.ready or 0) or job then return end
    if win.done then win:Hide(); if Q.Hub then Q.char.profMine = true; Q.Hub.Show("prof") end return end
    local l = {}
    for _, o in ipairs(win.list) do if not win.off[o.item] and (o.fit or 0) > 0 then l[#l + 1] = { item = o.item, n = o.fit } end end
    if #l > 0 and BH.Take(l) then draw() end
  end)
  win.no:SetScript("OnClick", function() win:Hide() end)
  win:EnableMouseWheel(true)
  win:SetScript("OnMouseWheel", function(_, d)
    local n = win.done and 0 or #win.list
    local at = max(0, min(n - MOST, win.from - d))
    if at ~= win.from then win.from = at; draw() end
  end)
  win.done = false
  win:SetScript("OnHide", function() win.done = false end)
  win:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusBankAsk") end
end
local function newRow()
  local r = CreateFrame("Button", nil, win)
  r:SetWidth(W - 32)
  T.RFill(r, T.c.bg2, 5); T.Border(r, T.c.line, 5)
  r.box = CreateFrame("Frame", nil, r); r.box:SetSize(18, 18); r.box:SetPoint("LEFT", 10, 0)
  T.RFill(r.box, { T.c.bg[1] * 0.6, T.c.bg[2] * 0.6, T.c.bg[3] * 0.6, 1 }, 4); T.Border(r.box, T.c.line, 4)
  r.tick = T.RFill(r.box, T.c.accent, 3, "OVERLAY", 0, 4)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(34, 34)
  r.name = text(r, 14, T.c.text); r.name:SetWordWrap(false)
  r.uses = text(r, 12, T.c.text); r.uses:SetWordWrap(true)
  r.stock = text(r, 11, T.c.dim); r.stock:SetWordWrap(true)
  r.out = text(r, 11, T.c.dim, "RIGHT"); r.out:SetPoint("TOPRIGHT", -10, -8)
  r.n = text(r, 20, T.c.gold, "RIGHT"); r.n:SetPoint("TOPRIGHT", -10, -21)
  r.of = text(r, 11, T.c.dim, "RIGHT"); r.of:SetPoint("TOPRIGHT", -10, -44)
  r:SetScript("OnClick", function(s)
    local o = s.o
    if not o or win.done or job or (o.fit or 0) < 1 and not win.off[o.item] then return end
    win.off[o.item] = not win.off[o.item] or nil
    draw()
  end)
  r:SetScript("OnEnter", function(s)
    if not s.o then return end
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, s.o.item) then GameTooltip:SetText(name(s.o.item)) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return r
end
-- one thing: how high it is
local function row(r, o, y)
  local on = not win.off[o.item] and (o.fit or 0) > 0
  r.o = o
  r:ClearAllPoints(); r:SetPoint("TOPLEFT", 16, -y)
  r.box:Show(); r.tick:SetShown(on)
  r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", 38, 0)
  T.Pic(r.icon, icon(o.item), 34, true)
  local tw = W - 32 - 82 - 96
  for _, f in ipairs({ r.name, r.uses, r.stock }) do f:ClearAllPoints(); f:SetWidth(tw) end
  r.name:SetPoint("TOPLEFT", 82, -8); r.name:SetText(name(o.item))
  local l = {}
  for i, b in ipairs(o.by) do
    if i > 3 then l[#l + 1] = L("and %d more", #o.by - 3) break end
    l[#l + 1] = L("%s for %d x %s", Q.Color(T.HEX.gold, tostring(b.k)), b.n, PG.RecipeName(b.s, MC.Rec(b.s)))
  end
  r.uses:SetPoint("TOPLEFT", 82, -26); r.uses:SetText(table.concat(l, "\n")); r.uses:Show()
  local h = 26 + high(r.uses, 13) + 3
  local c = T.c.dim
  if (o.fit or 0) < 1 then r.stock:SetText(L["No room in your bags for this one."]); c = T.c.bad
  elseif o.fit < o.n then r.stock:SetText(L("Only %d fit in your bags.", o.fit)); c = T.c.bad
  else r.stock:SetText(L("Your lists need %d in all, %d are in your bags.", o.need, o.bags) .. (o.make > 0 and " " .. L("%d you make yourself.", o.make) or "")) end
  r.stock:SetTextColor(c[1], c[2], c[3])
  r.stock:SetPoint("TOPLEFT", 82, -h); r.stock:Show()
  h = max(62, h + high(r.stock, 12) + 9)
  r.out:SetText(L["take out"]); r.out:Show()
  r.n:ClearAllPoints(); r.n:SetPoint("TOPRIGHT", -10, -21); r.n:SetText(on and tostring(o.fit) or "0")
  r.of:SetText(L("%d in the bank", o.bank)); r.of:Show()
  r:SetAlpha(on and 1 or 0.6)
  r:SetHeight(h); r:Show()
  return h
end
-- what came out
local function took(r, o, y)
  r.o = nil
  r:ClearAllPoints(); r:SetPoint("TOPLEFT", 16, -y)
  r.box:Hide(); r.uses:Hide(); r.stock:Hide(); r.out:Hide(); r.of:Hide()
  r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", 8, 0)
  T.Pic(r.icon, icon(o.item), 34, true)
  r.name:ClearAllPoints(); r.name:SetPoint("LEFT", 52, 0); r.name:SetWidth(W - 32 - 130); r.name:SetText(name(o.item))
  r.n:ClearAllPoints(); r.n:SetPoint("RIGHT", -10, 0); r.n:SetText("+" .. o.n)
  r:SetAlpha(1); r:SetHeight(46); r:Show()
  return 46
end
local function miss(m, over)
  local l = {}
  for it, n in pairs(m) do l[#l + 1] = { it, n } end
  table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  local t = {}
  for i, e in ipairs(l) do
    if i > 3 then t[#t + 1] = L("and %d more", #l - 3) break end
    t[#t + 1] = e[2] .. " x " .. name(e[1])
  end
  return #t > 0 and L(over and "Still missing: %s." or "Still missing after this: %s.", table.concat(t, ", ")) or nil
end
function draw()
  local y = 14
  local function put(f, s, gap) f:SetShown(s ~= nil); if s then f:SetText(s); f:ClearAllPoints(); f:SetPoint("TOPLEFT", 16, -y); y = y + high(f) + (gap or 6) end end
  local dim = T.c.dim
  local e, shown = win.done, nil
  win.room:SetTextColor(dim[1], dim[2], dim[3])
  local list = e and e.took or win.list
  local n = min(e and 8 or MOST, #list)
  if e then
    put(win.head, #e.took == 0 and L["Nothing was taken out"] or e.left > 0 and L["Taken out, but not all of it"] or L["Taken out"], 4)
    put(win.sub, e.why, 8)
    if not e.why then y = y + 6 end
    for i = 1, max(n, #win.rows) do
      if i <= n then win.rows[i] = win.rows[i] or newRow(); y = y + took(win.rows[i], list[i], y) + 5 elseif win.rows[i] then win.rows[i]:Hide() end
    end
    win.more:Hide()
    -- (what the next click in the Workbench makes)
    local lines = {}
    for _, p in ipairs((MC.Lines())) do if #MC.List(p[1]) > 0 then lines[#lines + 1] = p[1] end end
    put(win.room, Q.Hub and Q.Hub.CraftNext and #lines > 0 and Q.Hub.CraftNext(lines) or nil)
    local _, m = BH.List()
    put(win.after, miss(m, true))
    win.yes:SetText(L["Open the Workbench"]); win.no:SetText(L["Close"])
    win.yes:SetAlpha(1)
  else
    put(win.head, L["Your crafts need things from this bank"], 3)
    put(win.sub, L["Would you like to take them out?"], 9)
    local used, had = BH.Room(win.list, win.off)
    local picked, short = 0, false
    for _, o in ipairs(win.list) do
      if not win.off[o.item] and o.fit > 0 then picked = picked + 1 end
      short = short or o.fit < o.n
    end
    for i = 1, max(n, #win.rows) do
      if i <= n then win.rows[i] = win.rows[i] or newRow(); y = y + row(win.rows[i], list[win.from + i], y) + 5 elseif win.rows[i] then win.rows[i]:Hide() end
    end
    shown = #list - n
    win.more:SetShown(shown > 0)
    if shown > 0 then win.more:SetText(L("%d lines more: turn the mouse wheel", shown)); win.more:ClearAllPoints(); win.more:SetPoint("TOP", 0, -y); y = y + 18 end
    y = y + 4
    if short then local b = T.c.bad; win.room:SetTextColor(b[1], b[2], b[3]) end
    put(win.room, short and L["Your bags are too full for all of it. What fits comes along."] or used > 0 and L("Free bag places it takes: %d of %d.", used, had) or nil)
    put(win.after, miss(win.miss))
    win.yes:SetText(job and L["Taking them out..."] or picked == 0 and L["Nothing ticked"] or picked == #win.list and not short and L["Yes, take them out"] or L("Yes, take out %d of %d", picked, #win.list))
    win.no:SetText(job and L["Close"] or L["Not now"])
    win.yes:SetAlpha((job or picked == 0) and 0.5 or 1)
  end
  win:SetHeight(y + 8 + 34 + 16)
  local room = UIParent:GetHeight()
  local s = min(1.4, max(1, Q.db.guide.scale or 1))
  if type(room) == "number" and not Q.Secret(room) and room > 0 then s = max(0.6, min(s, (room - 40) / (y + 58))) end
  T.Scale(win, s)
end
-- asks: true when there was something to ask. again: you clicked for it
function BH.Show(again)
  if not open or job then return job ~= nil end
  -- (a banker who only opens what the whole account shares: your own can't be reached from there)
  local can = C_Bank and C_Bank.CanUseBank and Enum and Enum.BankType and Enum.BankType.Character
  if can then local ok, yes = pcall(C_Bank.CanUseBank, can); if ok and not Q.Secret(yes) and yes == false then return false end end
  local list, m = BH.List()
  if #list == 0 then return false end
  if not win then make() end
  if not win:IsShown() or win.done then win.off, win.from, win.ready = {}, 0, now() + 0.35 end
  win.done = false
  win.list, win.miss, asked = list, m, true
  win.from = max(0, min(#list - MOST, win.from))
  win:Show()
  draw()
  return true
end
function BH.Asked() return win ~= nil and win:IsShown() and win or nil end

-- ------------------------------------------------------------------ the bank opens
local function wanted() return Q.prefs and Q.prefs.bankAsk ~= false end
-- (what is in it can take a moment to arrive)
local visit = 0
local function look(v, k)
  if not open or v ~= visit or asked or not D:Ready() then return end
  if wanted() and BH.Show() then return end
  if k < 4 then Q.After(0.8, function() look(v, k + 1) end) end
end
Q:On("BANKFRAME_OPENED", function() open, asked, visit = true, false, visit + 1; local v = visit; Q.After(0.5, function() look(v, 1) end); if Q.Hub then Q.Hub.Soon(0.6) end end)
Q:On("BANKFRAME_CLOSED", function()
  open = false
  if job then finish(L["The bank was closed."]) end
  if win and win:IsShown() and not win.done then win:Hide() end
  if way and #(BH.List()) == 0 then BH.Stop() end
  if Q.Hub then Q.Hub.Soon() end
end)
-- the bags, the bank or your lists changed: the question goes by what is there now, and the arrow doesn't lead to a bank for nothing
local zoned = -10
Q:On("PLAYER_ENTERING_WORLD", function() zoned = now() end)
function BH.Changed()
  if not (win and win:IsShown() and not win.done) and not way then return end
  Q.Throttle("bankask", 0.3, function()
    if job then return end
    local list, m = BH.List()
    -- (right after a loading screen the game can count nothing at all: that ends no way)
    if #list == 0 and way and now() - zoned > 5 then BH.Stop() end
    if not (win and win:IsShown()) or win.done then return end
    if #list == 0 then win:Hide() return end
    win.list, win.miss, win.from = list, m, max(0, min(#list - MOST, win.from))
    draw()
  end)
end
Q:On("BAG_UPDATE_DELAYED", BH.Changed)
Q:On("QC_CRAFTLIST", BH.Changed)
