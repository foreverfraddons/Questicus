-- Economics > Auction house (design board MarketExchange, user 2026-12-26: "Add A and B As seperate tabs, A can take over the auction house tab"):
-- like a stock exchange. On the left the goods - what to do today, rising, falling, steady, wild, the biggest, what's in your bags, what you watch -
-- on the right one of them: its price day by day with its usual price, the highest and lowest seen, the likely range of the next five days and what
-- to do. Worked out in Market.lua; the chart is also used by the Trading desk (HubDesk.lua).
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local K = T.Kit
local MK = Q.Market
local NW = Q.Feeds
local LE = Q.Ledger
local floor, max, min, exp = math.floor, math.max, math.min, math.exp
local GREEN, RED, GOLD = { 0.5, 0.83, 0.54 }, { 1, 0.54, 0.44 }, { 0.94, 0.75, 0.38 }
local BAND, USUAL = { 0.45, 0.37, 0.72 }, { 0.66, 0.59, 0.91 }
local HM = {}
Q.MarketPage = HM

-- "4g 68s"; under 20 silver with the copper
local function m(v)
  v = floor((v or 0) + 0.5)
  if v >= 2000 and v < 1000000 then v = floor(v / 100 + 0.5) * 100 end
  return LE.Text(v)
end
HM.Money = m
-- a share as "+14%"; far up: "x3"
function HM.Move(r)
  if not r then return "" end
  if r >= 9.5 then return "x" .. floor(r + 1.5) end
  local p = floor(math.abs(r) * 100 + 0.5)
  return p == 0 and "0%" or (r > 0 and "+" or "-") .. p .. "%"
end
function HM.Color(r) return (not r or math.abs(r) < 0.03) and "text" or r > 0 and GREEN or RED end
function HM.Day(d)
  if d == MK.Today() then return L["Today"] end
  local t = d * 86400 + 43200
  -- (the day of the month and the month's number, as the game's own calendar writes them)
  return date and date(Q.GameLang and Q.GameLang() == "enUS" and "%b %d" or "%d.%m.", t):gsub(" 0", " ") or tostring(d)
end
-- buttons one after the other, on to the next line when there's no room; list = { { text, fn, sel, tip }, ... }; returns the y under them
function HM.Chips(c, x, y, w, list)
  local at = x
  for _, e in ipairs(list) do
    local bw, b = c:Button(at, y, 0, 24, e[1], e[2], { sel = e[3], tip = e[4] })
    if at > x and at + bw > x + w then
      at, y = x, y + 28
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", c.body, "TOPLEFT", at, -y)
    end
    at = at + bw + 4
  end
  return y + 24
end

-- ------------------------------------------------------------------ the chart
local function scaled(lo, hi, h) return function(v) return (hi - v) / max(1e-9, hi - lo) * h end end
-- a small line of the last days
function HM.Spark(c, x, y, w, h, d, color)
  local lo, hi = d.lo, d.hi
  local n = max(1, d.last - d.first)
  local Y = scaled(lo, hi, h - 2)
  local px, py
  for k = d.first, d.last do
    if d.s[k] then
      local a, b = x + (k - d.first) / n * w, y + 1 + (hi > lo and Y(d.s[k]) or h / 2)
      if px then c:Line(px, py, a, b, color or "dim", 1, 1.3, "thin") end
      px, py = a, b
    end
  end
end
-- between two lines (functions of the day), three dots at a time: a surface with a slope
local function fill(c, X, from, to, top, low, color, alpha)
  local x0, x1 = X(from), X(to)
  local x = floor(x0)
  while x < x1 do
    local w = min(3, x1 - x)
    if w < 0.5 then break end
    local k = from + (x + w / 2 - x0) / max(1e-9, x1 - x0) * (to - from)
    local a, b = top(k), low(k)
    if a and b and b > a then c:Rect(x, a, w, b - a, color, alpha) end
    x = x + w
  end
end
-- o = { days = how many are shown, ahead = the likely range too, small = few words }
function HM.Chart(c, x, y, w, h, d, o)
  local span = min(o.days or 30, d.last - d.first + 1)
  span = max(span, 5)
  local from, ahead = d.last - span + 1, o.ahead and 5 or 0
  local us = {}
  for k = from, d.last do us[k] = MK.Usual(d, k) end
  local lk
  if ahead > 0 then lk = { [0] = { d.c, d.c, d.c } }; for i, k in ipairs({ 1, 3, 5 }) do local a, b, e = MK.Likely(d, i); lk[k] = { a, b, e } end end
  local lo, hi
  local function see(v) if v then lo, hi = min(lo or v, v), max(hi or v, v) end end
  for k = from, d.last do see(d.s[k]); see(us[k]) end
  if lk then for _, t in pairs(lk) do see(t[1]); see(t[3]) end end
  hi, lo = hi * 1.04, lo * 0.94
  local left = 58
  local cw, ch = w - left - 12, h - 24
  local n = span - 1 + ahead
  local function X(k) return x + left + (k - from) / n * cw end
  local S = scaled(lo, hi, ch)
  local function Y(v) return y + max(0, min(ch, S(v))) end
  for i = 0, 2 do
    local v = hi - (hi - lo) * (0.08 + i * 0.42)
    c:Rect(x + left, Y(v), cw, 1, "line", 0.8)
    c:Text(x + left - 8, Y(v) - 6, left - 8, m(v), 12, "dim", { right = true })
  end
  -- its usual price, with what counts as usual around it
  local around = d.calm == 0 and 0.08 or 0.15
  local pk
  for k = from, d.last do
    if us[k] then
      if pk then
        local a0, a1, k0 = us[pk], us[k], pk
        local function at(q) return a0 + (a1 - a0) * (q - k0) / (k - k0) end
        fill(c, X, k0, k, function(q) return Y(at(q) * (1 + around)) end, function(q) return Y(at(q) * (1 - around)) end, BAND, 0.22)
        c:Line(X(k0), Y(a0), X(k), Y(a1), USUAL, 0.9, 1.2, "thin")
      end
      pk = k
    end
  end
  if lk then
    local p = 0
    for _, k in ipairs({ 1, 3, 5 }) do
      local a, b, k0 = lk[p], lk[k], p
      local function at(i, q) return a[i] + (b[i] - a[i]) * (q - d.last - k0) / (k - k0) end
      fill(c, X, d.last + k0, d.last + k, function(q) return Y(at(3, q)) end, function(q) return Y(at(1, q)) end, GOLD, 0.18)
      c:Line(X(d.last + k0), Y(a[2]), X(d.last + k), Y(b[2]), GOLD, 0.9, 1.2, "thin")
      p = k
    end
  end
  c:Rect(X(d.last), y, 1, ch, "dim", 0.5)
  -- the price
  local px, py, mx, mn
  for k = from, d.last do
    local v = d.s[k]
    if v then
      local a, b = X(k), Y(v)
      if px then c:Line(px, py, a, b, "text", 1, 1.8, "thin") end
      px, py = a, b
      if not mx or v > d.s[mx] then mx = k end
      if not mn or v < d.s[mn] then mn = k end
    end
  end
  local function dot(k, color) c:Round(X(k) - 4, Y(d.s[k]) - 4, 8, 8, color, 1, "bg") end
  if mx ~= mn then dot(mx, GREEN); dot(mn, RED) end
  if d.last ~= mx and d.last ~= mn then dot(d.last, "text") end
  -- a column a day: what it was
  local cell = cw / n
  for k = from, d.last do
    local v = d.s[k]
    c:Card(X(k) - cell / 2, y, cell, ch, { flat = true, tip = { HM.Day(k) .. ": " .. (v and m(v) or L["not seen"]), us[k] and L("Usual price then: %s", m(us[k])) or false, d.q[k] and L("On sale: %d", d.q[k]) or false } })
  end
  for i, k in ipairs({ 1, 3, 5 }) do
    if lk then
      local x0 = X(d.last + (i == 1 and 0.5 or i == 2 and 2 or 4))
      c:Card(x0, y, X(d.last + (i == 1 and 2 or i == 2 and 4 or 5)) - x0, ch, { flat = true, tip = { k == 1 and L["Likely tomorrow"] or L("Likely in %d days", k), m(lk[k][1]) .. " - " .. m(lk[k][3]), L["Half of all similar cases ended in this range."] } })
    end
  end
  -- the days under it
  local every = max(1, math.ceil((o.small and 78 or 62) / cell))
  local k = d.last
  while k >= from do
    c:Text(X(k) - 40, y + h - 14, 80, HM.Day(k), 12, "dim", { center = true })
    k = k - every
  end
end
function HM.Legend(c, x, y, w)
  local at = x
  for _, e in ipairs({ { L["Price"], "text", 3 }, { L["Usual price, last 7 days"], BAND, 9 }, { L["Likely, next 5 days"], { 0.5, 0.42, 0.22 }, 9 }, { L["Highest"], GREEN, 7 }, { L["Lowest"], RED, 7 } }) do
    local fs = c:Text(at + 15, y, 0, e[1], 12, "dim")
    local tw = fs:GetStringWidth() or 60
    if Q.Secret(tw) then tw = 60 end
    if at + 15 + tw > x + w then fs:SetText("") break end
    c:Rect(at, y + 6 - floor(e[3] / 2), 10, e[3], e[2])
    at = at + 15 + tw + 13
  end
end

-- nothing to show yet: why, and what helps. Returns the y under it, or nil when there are prices
function HM.Empty(c, w, y)
  if MK.now and #MK.list > 0 then return nil end
  local text
  if not MK.Ready() and not MK.now then text = MK.Busy() and L["Working out the prices..."] or L["No prices yet."]
  elseif #MK.list == 0 then text = L["No prices of your auction house yet. Open it once and stay there until the scan is done (some seconds): ForeverDB's collector or EyeKneed reads it. After four days of scans the usual prices are known, too."] end
  if not text then return nil end
  local _, h = c:Text(0, y + 6, w, text, 13, "dim", { wrap = true })
  if MK.Busy() then return y + h + 20 end
  c:Button(0, y + h + 14, 0, 24, L["Take me to an auction house"], function() Q.Places.Auction() end)
  return y + h + 48
end

-- ------------------------------------------------------------------ the page
local function by(f) return function() local l = {}; for _, d in ipairs(MK.list) do if f(d) then l[#l + 1] = d end end table.sort(l, function(a, b) local x, y = f(a), f(b); if x ~= y then return x > y end return a.m > b.m end) return l end end
local function only(f) return function() local l = {}; for _, d in ipairs(MK.list) do if f(d) then l[#l + 1] = d end end return l end end
local function bagList()
  local l = {}
  for _, e in ipairs((NW.BagGain())) do l[#l + 1] = MK.by[e.id] and setmetatable({ have = e.n, gain = e.gain }, { __index = MK.by[e.id] }) or { id = e.id, have = e.n, gain = e.gain, c = e.p, bare = true } end
  return l
end
local function watched()
  local l = {}
  for _, id in ipairs(NW.Watch()) do
    local d = MK.by[id]
    if not d then
      local p, how = Q.ProfGuide.Price(id)
      if how ~= "auction" then p = nil end
      if p then NW.Eco.note(id, p) end
      local ch = p and NW.Change(id, p)
      d = { id = id, c = p, d7 = ch and ch / 100 or nil, bare = true }
    end
    l[#l + 1] = d
  end
  return l
end
HM.VIEWS = {
  { "todo", "To do", function()
    local l = only(function(d) return d.kind == "buy" or d.kind == "sell" end)()
    table.sort(l, function(a, b) if a.kind ~= b.kind then return a.kind == "sell" end if a.m ~= b.m then return a.m > b.m end return a.id < b.id end)
    return l
  end },
  { "up", "Rising", by(function(d) return d.d7 and d.d7 > 0 and d.d7 end) }, { "down", "Falling", by(function(d) return d.d7 and d.d7 < 0 and -d.d7 end) },
  { "steady", "Steady", only(function(d) return d.calm == 0 end) }, { "wild", "Wild", by(function(d) return d.calm == 2 and d.v end) },
  { "big", "Biggest", function() return MK.list end }, { "bags", "In your bags", bagList }, { "watch", "Watched", watched },
}
local ROW = 38
local function tile(c, x, y, w, text, under, color) c:Text(x, y, w, text, 14, color or "text"); c:Text(x, y + 19, w, under, 12, "dim") end
-- one of them on EyeKneed's shopping list, and what's on it shown
function HM.Shop(id)
  local before = HB.ListNow()
  Q.GearGuide.Shopping(id, 1)
  if before then HB.ShowList(before, id, (K.ItemLook(id))) end
end
-- under a good: the list for the auction house, a farm route for it, the way to sell what you carry of it; returns the y under them
local function ways(c, x, y, d)
  local bx = x
  local function add(text, fn, tip) bx = bx + c:Button(bx, y, 0, 24, text, fn, { tip = tip }) + 6 end
  local E = _G.EyeKneed
  if type(E) == "table" and type(E.Shop) == "table" and E.Shop.Add then add(L["Shopping list"], function() HM.Shop(d.id) end, L["Puts it on EyeKneed's shopping list for the auction house. Nothing is paid yet."]) end
  if type(E) == "table" and type(E.Farm) == "table" and E.Farm.Add and Q.ProfGuide.CanFarm(d.id) then add(L["Farm route"], function()
    -- (on the list already: its number stays)
    local ok, on = pcall(E.Farm.Find or function() end, d.id)
    if not (ok and on) then Q.ProfGuide.Farm(d.id, 0) end
    if E.Farm.Open then pcall(E.Farm.Open) end end, L["Puts it on EyeKneed's farm list, with a route"]) end
  add(L["Take me to an auction house"], function() Q.Places.Auction() end)
  return y + 32
end
function HM.Watching(id) for _, i in ipairs(NW.Watch()) do if i == id then return true end end return false end
-- (prices that aren't today's: said at the top; returns the y under it)
function HM.Old(c, w, y)
  if not MK.now or MK.Age() < 1 or #MK.list == 0 then return y end
  local bw = c:Button(w, y - 5, 0, 24, L["Take me to an auction house"], function() Q.Places.Auction() end, { right = true })
  local _, h = c:Text(0, y, w - bw - 12, MK.Age() == 1 and L["These are yesterday's prices. Open the auction house for today's."] or L("These prices are %d days old. Open the auction house for today's.", MK.Age()), 12, "gold", { wrap = true })
  return y + max(h, 20) + 10
end
function HM.Draw(c, w, y, st)
  MK.Ready()
  local now = MK.now
  -- (without a market there are still the things you watch and what's in your bags: Auctionator knows prices, too)
  local bare = not now or #MK.list == 0
  if bare then
    y = HM.Empty(c, w, y) or y
    if st.mview ~= "bags" then st.mview = "watch" end
  end
  y = HM.Old(c, w, y)
  -- the market in one line
  if not bare then
  c:Card(0, y, w, 48, { under = true })
  local ix = now.index
  local cw = floor((w - 24) / 5)
  if #ix > 1 then
    local lo, hi = 9e9, 0
    for _, e in ipairs(ix) do lo, hi = min(lo, e[2]), max(hi, e[2]) end
    local Y = scaled(lo, hi, 28)
    local px, py
    for _, e in ipairs(ix) do
      local a, b = 12 + (e[1] - ix[1][1]) / max(1, ix[#ix][1] - ix[1][1]) * 52, y + 10 + (hi > lo and Y(e[2]) or 14)
      if px then c:Line(px, py, a, b, ix[#ix][2] < 1 and RED or GREEN, 1, 1.5, "thin") end
      px, py = a, b
    end
    local r = ix[#ix][2] - 1
    tile(c, 74, y + 8, cw + 40, math.abs(r) < 0.005 and L["Unchanged"] or r < 0 and L("%d%% cheaper", floor(-r * 100 + 0.5)) or L("%d%% dearer", floor(r * 100 + 0.5)), L("60 biggest since %s", HM.Day(ix[1][1])), r < 0 and RED or GREEN)
  else tile(c, 14, y + 8, cw + 90, "-", L["The whole market"]) end
  local q = floor((w - 74 - cw - 50) / 4)
  for i, e in ipairs({ { now.up, L["Up in a day"], GREEN }, { now.down, L["Down in a day"], RED }, { now.low, L["At their lowest"], "text" }, { now.high, L["At their highest"], "text" } }) do tile(c, 124 + cw + (i - 1) * q, y + 8, q - 6, tostring(e[1]), e[2], e[3]) end
  y = y + 58
  end
  -- the goods
  local lw = min(300, floor(w * 0.375))
  local x0, W = lw + 14, w - lw - 14
  local view = HM.VIEWS[1]
  for _, v in ipairs(HM.VIEWS) do if v[1] == st.mview then view = v end end
  local chips = {}
  for i, v in ipairs(HM.VIEWS) do if not bare or v[1] == "bags" or v[1] == "watch" then chips[#chips + 1] = { L[v[2]], function() st.mview, st.moff = v[1], 0; HB.Refresh() end, v == view } end end
  local ly = HM.Chips(c, 0, y, lw, chips) + 8
  local list = view[3]()
  local cur = st.mid and (MK.by[st.mid] or nil)
  if st.mid and not cur then for _, d in ipairs(list) do if d.id == st.mid then cur = d end end end
  cur = cur or list[1] or MK.list[1]
  local RH = bare and 420 or 602                                  -- (how high the right side is)
  local fit = max(4, floor((y + RH - ly) / (ROW + 3)))
  local top = max(0, min(#list - fit, st.moff or 0))
  local function off(v) st.moff = max(0, min(#list - fit, v)); HB.Refresh() end
  if #list == 0 then c:Text(4, ly + 4, lw - 8, view[1] == "todo" and L["Nothing stands out today: no good is far over or under what it should cost."] or L["Nothing here right now."], 12, "dim", { wrap = true }) end
  local rw = #list > fit and lw - 12 or lw
  for i = 1, min(fit, #list - top) do
    local d = list[top + i]
    local ry = ly + (i - 1) * (ROW + 3)
    local nm, icon, ql, there = K.ItemLook(d.id)
    if not there then HB.loading = true end
    c:Card(0, ry, rw, ROW, { sel = d.id == cur.id, item = d.id, fn = function() st.mid = d.id; HB.Refresh() end })
    c:Icon(7, ry + 8, 22, icon, ql)
    c:Text(36, ry + 6, rw - 36 - 132, (d.have or 1) > 1 and d.have .. "x " .. nm or nm, 12, ql)
    local kd = MK.KIND[d.kind or "none"]
    c:Text(36, ry + 21, rw - 36 - 132, d.gain and L("+%s over a vendor", m(d.gain)) or not d.bare and L[kd[1]] or "", 12, d.gain and GREEN or kd[2] == "text" and "dim" or kd[2])
    if not d.bare then HM.Spark(c, rw - 126, ry + 9, 34, 20, d, HM.Color(d.d7)) end
    c:Text(rw - 8, ry + 6, 80, d.c and m(d.c) or "-", 12, "text", { right = true })
    c:Text(rw - 8, ry + 21, 80, HM.Move(d.d7), 12, HM.Color(d.d7), { right = true })
  end
  if #list > fit then
    c:Slide(lw - 4, ly, fit * (ROW + 3) - 3, #list, fit, top, off)
    c:Wheel(0, ly, lw, fit * (ROW + 3), function(v) off(top - v * 3) end)
  end
  -- one of them
  if not cur then return y + RH end
  local d = cur
  local nm, icon, ql = K.ItemLook(d.id)
  local H1 = d.bare and 70 or 352
  c:Card(x0, y, W, H1, { under = true })
  c:Icon(x0 + 13, y + 13, 34, icon, ql, nil)
  c:Card(x0 + 10, y + 10, 40, 40, { flat = true, item = d.id })
  c:Text(x0 + 58, y + 11, W - 58 - 180, nm, 15, ql)
  c:Text(x0 + 58, y + 30, 96, d.c and m(d.c) or L["no price"], 17, "text")
  if d.d1 then c:Text(x0 + 160, y + 35, 96, L("%s in a day", HM.Move(d.d1)), 12, HM.Color(d.d1)) end
  if d.d7 then c:Text(x0 + 258, y + 35, 120, L("%s in 7 days", HM.Move(d.d7)), 12, HM.Color(d.d7)) end
  local on = HM.Watching(d.id)
  c:Tabs(x0 + W - 9, y + 11, { { on and L["Watching"] or L["Watch"], function() NW.SetWatch(d.id, not on); HB.Refresh() end, on, on and L["Stop watching it"] or L["Keeps it under Watched, and on the first page"] },
    not d.bare and { L["7 days"], function() st.mspan = 7; HB.Refresh() end, st.mspan == 7 } or nil, not d.bare and { L["All"], function() st.mspan = nil; HB.Refresh() end, st.mspan ~= 7 } or nil })
  if d.bare then
    local _, h = c:Text(x0, y + H1 + 10, W, bare and L["Its price as you last saw it (EyeKneed or Auctionator)."] or L["Too few of it are on sale, or it's worth too little, to follow its price."], 12, "dim", { wrap = true })
    return max(y + RH, ways(c, x0, y + H1 + h + 20, d))
  end
  HM.Chart(c, x0 + 8, y + 64, W - 20, 232, d, { days = st.mspan, ahead = d.e ~= nil })
  HM.Legend(c, x0 + 14, y + 307, W - 26)
  local a, _, b = MK.Likely(d, 2)
  if d.e then c:Text(x0 + 14, y + 328, W - 26, L("Likely in 3 days: %s to %s. Half of all similar cases ended in this range.", m(a), m(b)), 12, "gold") end
  local yy = y + H1 + 8
  c:Card(x0, yy, W, 62, { under = true })
  local qw = floor((W - 16) / 5)
  local few = (d.x or 0) > 0.35 and L["More than usual"] or (d.x or 0) < -0.35 and L["Fewer than usual"] or L["As usual"]
  for i, e in ipairs({ { L["Highest seen"], m(d.hi), HM.Day(d.hid) }, { L["Lowest seen"], m(d.lo), HM.Day(d.lod) }, { L["Other realms"], d.o and m(d.o) or "-", d.o and L("%s here", HM.Move(exp(d.g) - 1)) or L["Not known"] },
    { L["On sale"], BreakUpLargeNumbers and BreakUpLargeNumbers(d.a) or tostring(d.a), few }, { L["The price"], MK.Steady(d), MK.Moves(d) and L("about %d%% a day", MK.Moves(d)) or "" } }) do
    local cx = x0 + 13 + (i - 1) * qw
    c:Text(cx, yy + 9, qw - 6, e[1], 12, "dim"); c:Text(cx, yy + 24, qw - 6, e[2], 13, "text"); c:Text(cx, yy + 42, qw - 6, e[3], 12, "dim")
  end
  yy = yy + 70
  -- what to do
  local kd = MK.KIND[d.kind]
  local pw = 176
  local tx = W - pw - 40
  c:Text(x0 + 14, yy + 11, tx, L[kd[1]], 15, kd[2])
  local _, th = c:Text(x0 + 14, yy + 33, tx, MK.Why(d), 12, "text", { wrap = true })
  local rows = {}
  if d.kind == "buy" then rows = { { L["Buy under"], m(MK.BuyUnder(d)), GREEN }, { L["Sell at"], m(d.u), GOLD }, { L["If it works, each"], "+" .. m(d.u * (1 - MK.CUT) - d.c), "text" }, { L["Give up after"], L("%d days", 5), "text" } }
  elseif d.kind == "sell" or d.kind == "high" then rows = { { L["Sell at"], m(d.c), GOLD }, { L["You get"], m(d.c * (1 - MK.CUT)), "text" }, { L["Usual price"], m(d.u), "text" } }
  elseif d.u then rows = { { L["Usual price"], m(d.u), "text" }, { L["Worth buying under"], m(MK.BuyUnder(d)), GREEN } } end
  local py = yy + 12
  for _, r in ipairs(rows) do c:Text(x0 + W - 14 - pw, py, pw - 66, r[1], 12, "dim"); c:Text(x0 + W - 14, py, 90, r[2], 12, r[3], { right = true }); py = py + 18 end
  local BH = max(33 + th + 12, py - yy + 8)
  if (d.kind == "buy" or d.kind == "sell") and Q.Desk then
    c:Button(x0 + W - 14, max(py + 4, yy + BH - 34), 0, 26, L["On the trading desk"], function() Q.DeskPage.Open(d) end, { right = true, sel = true, tip = L["The plan for it, step by step, and the way there"] })
    BH = max(BH, py - yy + 40)
  end
  c:Card(x0, yy, W, BH, { under = true, line = kd[2] })
  return max(y + RH, ways(c, x0, yy + BH + 8, d)) + 6
end
Q:On("QC_MARKET", function() if HB.Shown("eco") then HB.Soon(0.1) end end)
