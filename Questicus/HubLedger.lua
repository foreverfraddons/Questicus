-- "Your gold" (design boards GoldTile and GoldBook, user 2026-12-26: "The gold page is perfect build it."): the tile on the Economics page -
-- all your characters together, a bar a day, who made it on the mouse - and the page behind it: a character or all of them, a day, a week or a
-- month, where it came from, where it went, and every entry. Written down by Ledger.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local LE = Q.Ledger
local floor, max, min = math.floor, math.max, math.min
local GREEN, RED, COST, GREY = { 0.5, 0.83, 0.54 }, { 1, 0.54, 0.44 }, { 0.71, 0.38, 0.31 }, { 0.5, 0.5, 0.5 }
local SRC = { quest = { 0.94, 0.75, 0.38 }, coin = { 0.88, 0.66, 0.5 }, vendor = { 0.5, 0.69, 0.63 }, ah = { 0.44, 0.66, 0.85 }, other = { 0.66, 0.58, 0.78 } }
local MOST = 6                                 -- characters with a colour of their own in the bars; the rest is one grey part
local WORD = {}
for _, l in ipairs({ LE.IN, LE.OUT }) do for _, e in ipairs(l) do WORD[e[1]] = e[2] end end

-- copper as words: from 100 gold on without the small change
local function m(v)
  v = floor(math.abs(v) + 0.5)
  local g, s, k = floor(v / 10000), floor(v / 100) % 100, v % 100
  if g >= 100 then return L("%sg", BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)) end
  if g > 0 then return s > 0 and L("%dg %ds", g, s) or L("%dg", g) end
  if s > 0 then return k > 0 and L("%ds %dc", s, k) or L("%ds", s) end
  return L("%dc", k)
end
LE.Text = m
local function signed(v) return (v < 0 and "-" or "+") .. m(v) end

-- the days shown, oldest first: { iso, back }
local function days(n)
  local d = date("*t")
  local noon = time({ year = d.year, month = d.month, day = d.day, hour = 12 })
  local out = {}
  for back = n - 1, 0, -1 do out[#out + 1] = { LE.Day(noon - back * 86400), back } end
  return out
end
local function dayText(d) return d[2] == 0 and L["Today"] or d[2] == 1 and L["Yesterday"] or HB.DayName(d[1]) .. " " .. (tonumber(d[1]:sub(9, 10)) or "") end
-- everyone with a colour: the class's; a second one of a class a shade darker, a third lighter
local function people()
  local l, seen = LE.Chars(), {}
  for _, p in ipairs(l) do
    local cls = p.e.class or "?"
    local k = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[cls] or { r = 0.8, g = 0.8, b = 0.8 }
    local n = seen[cls] or 0
    seen[cls] = n + 1
    local f = ({ [0] = 1, 0.68, 0.85, 0.52 })[n % 4]
    p.color = { k.r * f, k.g * f, k.b * f }
  end
  return l
end
-- the parts of a day (or of several): { copper, colour, name }, what's one part: a source of one character, or a character
local function parts(l, one, ds, src)
  local out, rest = {}, 0
  if one then
    for _, s in ipairs(LE.IN) do
      if not src or src == s[1] then
        local v = 0
        for _, d in ipairs(ds) do v = v + LE.Sum(one.e, d[1], "i", s[1]) end
        out[#out + 1] = { v, SRC[s[1]], L[s[2]] }
      end
    end
    return out
  end
  for _, p in ipairs(l) do
    local v = 0
    for _, d in ipairs(ds) do v = v + LE.Sum(p.e, d[1], "i", src) end
    if p.shown then out[#out + 1] = { v, p.color, p.e.name } else rest = rest + v end
  end
  if rest > 0 then out[#out + 1] = { rest, GREY, L["Others"] } end
  return out
end
-- which characters get a part of their own: those who made the most in these days
local function rank(l, ds)
  local r = {}
  for i, p in ipairs(l) do local v = 0; for _, d in ipairs(ds) do v = v + LE.Sum(p.e, d[1], "i") end; p.made, p.shown = v, false; r[i] = p end
  table.sort(r, function(a, b) if a.made ~= b.made then return a.made > b.made end return a.key < b.key end)
  for i = 1, min(MOST, #r) do r[i].shown = r[i].made > 0 end
end
local function total(l) local s = 0; for _, p in ipairs(l) do s = s + p[1] end return s end
local function tip(d, l)
  local sum = total(l)
  local out = { dayText(d) .. ": " .. (sum > 0 and signed(sum) or L["nothing made"]) }
  for _, p in ipairs(l) do if p[1] > 0 then out[#out + 1] = Q.Color(T.ToHex(p[2]), p[3]) .. "  |cffffffff" .. signed(p[1]) .. "|r" end end
  return out
end
-- the bars: o = { l, one, src, sel = the day picked (iso), pick(day), label(d) }
local function bars(c, x, y, w, h, ds, o)
  local each, top = {}, 1
  for i, d in ipairs(ds) do each[i] = parts(o.l, o.one, { d }, o.src); top = max(top, total(each[i])) end
  local bw = w / #ds
  local gap = #ds > 7 and 1.5 or 4
  local room = h - 26
  for i, d in ipairs(ds) do
    local bx = x + (i - 1) * bw
    local on = o.sel == d[1]
    c:Card(bx, y, bw, h, { flat = not on, sel = on, fn = o.pick and function() o.pick(d) end or nil, tip = tip(d, each[i]) })
    local by = y + h - 20
    if total(each[i]) == 0 then c:Rect(bx + gap, by - 1, bw - 2 * gap, 1, "line") end
    for k = #each[i], 1, -1 do
      local p = each[i][k]
      local ph = p[1] > 0 and max(1, room * p[1] / top) or 0
      if ph > 0 then by = by - ph; c:Rect(bx + gap, by, bw - 2 * gap, ph, p[2], o.sel and not on and 0.55 or 1) end
    end
    c:Text(bx - 4, y + h - 15, bw + 8, o.label(d, i), 12, (on or d[2] == 0) and "text" or "dim", { center = true })
  end
end
local function started(l) for _, p in ipairs(l) do if type(p.e.days) == "table" and next(p.e.days) then return true end end return false end

-- ------------------------------------------------------------------ the tile
function HB.GoldTile(c, x, y, w, h, st)
  local l, ds = people(), days(7)
  rank(l, ds)
  local function openBook(d) return function() st.book, st.bwho, st.bsrc, st.bspan, st.bday = true, nil, nil, 7, d and d[1] or nil; HB.canvasTop(); HB.Refresh() end end
  c:Card(x, y, w, h, { under = true, fn = openBook() })
  local sum = 0
  for _, p in ipairs(l) do sum = sum + p.e.money end
  c:Text(x + 13, y + 12, w * 0.5, L["Your gold"], 14, "accent")
  c:Text(x + w - 13, y + 13, w * 0.5, #l == 1 and L["1 character"] or L("%d characters", #l), 12, "dim", { right = true })
  c:Text(x + 13, y + 34, w * 0.6, m(sum), 22, "text")
  local made = total(parts(l, nil, { ds[7] }))
  if made > 0 then c:Text(x + w - 13, y + 41, w * 0.42, L("%s today", signed(made)), 12, GREEN, { right = true }) end
  bars(c, x + 10, y + 62, w - 20, h - 86, ds, { l = l, pick = function(d) openBook(d)() end, label = function(d) return HB.DayName(d[1]) end })
  c:Text(x + 13, y + h - 20, w - 26, started(l) and L["Click for every coin: what, when and who"] or L["Counted from today on."], 12, "dim")
end

-- ------------------------------------------------------------------ the page
local function when(t)
  local mil = GetCVar and GetCVar("timeMgrUseMilitaryTime") == "1"
  local h = date(mil and "%H:%M" or "%I:%M %p", t):gsub("^0", mil and "0" or "")
  local iso = LE.Day(t)
  local back = floor((time() - t) / 86400 + 0.5)
  return (iso == LE.Day() and L["Today"] or iso == LE.Day(time() - 86400) and L["Yesterday"] or dayText({ iso, max(2, back) })) .. ", " .. h
end
-- an entry in words
local PLAIN = { quest = "Quest handed in", coin = "Coins from mobs", vendor = "Sold to vendors", repair = "Repaired", train = "Training", buy = "Bought from vendors", ahbuy = "Auction purchase", fly = "Flight", fee = "Auction fee", rest = "Something else" }
local function what(e)
  local kind, w, n, name = e[2], e[4], tonumber(e[5]) or 1, e[6]
  local s
  if kind == "quest" then s = name or L["Quest handed in"]
  elseif kind == "ah" and w == "Sold" and name then s = L("%s sold", name)
  elseif kind == "ahbuy" and w == "Bid given back" and name then s = L("%s: outbid, your bid came back", name)
  else
    s = L[w and (w == "Mail" or w == "Trade" or w == "Auction house" or w == "Something else") and w or PLAIN[kind] or WORD[kind] or "Something else"]
    if name then s = s .. ", " .. name end
  end
  return n > 1 and s .. " (" .. n .. "x)" or s
end
LE.What = what
local SPANS = { { 1, "Today" }, { 7, "7 days" }, { 30, "30 days" } }
local function big(c, x, y, w, text, under, color)
  c:Text(x, y, w, text, 20, color); c:Text(x, y + 25, w, under, 12, "dim")
end
function HB.GoldBook(c, w, y, st)
  local l = people()
  local span = st.bspan or 7
  local shown = days(max(7, span))
  local cnt = {}
  for _, d in ipairs(shown) do if st.bday and d[1] == st.bday or not st.bday and d[2] < span then cnt[#cnt + 1] = d end end
  -- (a day picked yesterday, before midnight, that isn't shown any more)
  if #cnt == 0 then st.bday = nil; for _, d in ipairs(shown) do if d[2] < span then cnt[#cnt + 1] = d end end end
  rank(l, shown)
  local one
  for _, p in ipairs(l) do if p.key == st.bwho then one = p end end
  local who = one and { one } or l
  local src = st.bsrc
  local function set(f) return function() f(); HB.Refresh() end end
  local bx = c:Button(0, y, 0, 26, L["Back to Economics"], function() st.book = nil; HB.canvasTop(); HB.Refresh() end)
  c:Text((tonumber(bx) or 150) + 14, y + 5, w * 0.3, L["Your gold"], 16, "accent")
  local tx = w
  for i = #SPANS, 1, -1 do
    local s = SPANS[i]
    tx = tx - c:Button(tx, y, 0, 26, L[s[2]], set(function() st.bspan, st.bday = s[1], nil end), { sel = span == s[1] and not st.bday, right = true }) - 5
  end
  y = y + 38
  -- the characters
  local nw = min(216, floor(w * 0.28))
  local x0, W = nw + 14, w - nw - 14
  local function net(ps) local v = 0; for _, p in ipairs(ps) do for _, d in ipairs(cnt) do v = v + LE.Sum(p.e, d[1], "i") - LE.Sum(p.e, d[1], "o") end end return v end
  local ny = y
  local function row(p, name, sub, color, has, v, sel, fn, right)
    c:Card(0, ny, nw, 42, { sel = sel, fn = fn, right = right, tip = p and { name, sub, L("Seen last: %s", when(p.e.t or time())), not p.mine and L["Right-click: forget this character"] or false } or nil })
    c:Rect(7, ny + 7, 3, 28, color)
    c:Text(17, ny + 7, nw * 0.5, name, 13, "gold"); c:Text(nw - 9, ny + 7, nw * 0.45, m(has), 13, "text", { right = true })
    c:Text(17, ny + 24, nw * 0.55, sub, 12, "dim")
    if v ~= 0 then c:Text(nw - 9, ny + 24, nw * 0.42, signed(v), 12, v < 0 and RED or GREEN, { right = true }) end
    ny = ny + 46
  end
  local sum = 0
  for _, p in ipairs(l) do sum = sum + p.e.money end
  row(nil, L["All characters"], #l == 1 and L["1 character"] or L("%d characters", #l), "accent", sum, net(l), not one, set(function() st.bwho, st.bsrc = nil, nil end))
  local most = st.ball and #l or min(#l, 10)
  -- (the one you picked is always there)
  for i, p in ipairs(l) do
    if i <= most or p == one then
      local cls = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[p.e.class or ""] or ""
      local drop = st.bdrop == p.key and GetTime() - (st.bdropAt or 0) < 6 and L["Right-click again: forget"]
      row(p, p.e.name, drop or cls ~= "" and L("%s, level %d", cls, p.e.level or 1) or L("Level %s", p.e.level or 1), p.color, p.e.money, net({ p }), p == one, set(function() st.bwho, st.bsrc = p.key, nil end),
        -- (a character that's gone: twice, so it isn't a slip of the hand)
        not p.mine and function()
          if st.bdrop == p.key and GetTime() - (st.bdropAt or 0) < 6 then LE.Forget(p.key); st.bdrop = nil; if st.bwho == p.key then st.bwho = nil end
          else st.bdrop, st.bdropAt = p.key, GetTime(); Q.After(6.1, function() if HB.Shown("eco") then HB.Soon() end end) end
          HB.Refresh()
        end or nil)
    end
  end
  if #l > 10 then c:Button(0, ny, nw, 24, st.ball and L["Show fewer"] or L("Show all %d", #l), set(function() st.ball = not st.ball or nil end)); ny = ny + 30 end
  local _, nh = c:Text(2, ny + 4, nw - 4, L["A character shows up here after you have logged it in once. What moves between your own characters is not counted as made or spent."], 12, "dim", { wrap = true })
  ny = ny + nh + 12
  -- the sums
  local made, spent, hours = 0, 0, 0
  for _, p in ipairs(who) do for _, d in ipairs(cnt) do made = made + LE.Sum(p.e, d[1], "i", src); spent = spent + LE.Sum(p.e, d[1], "o"); hours = hours + LE.Played(p.e, d[1]) / 3600 end end
  local q = floor(W / 4)
  big(c, x0 + 4, y, q, m(one and one.e.money or sum), one and L("On %s now", one.e.name) or L["On all characters now"], "gold")
  big(c, x0 + 4 + q, y, q, signed(made), L["Made"], GREEN)
  big(c, x0 + 4 + 2 * q, y, q, m(spent), L["Spent"], RED)
  big(c, x0 + 4 + 3 * q, y, q, hours >= 0.25 and m(made / hours) or "-", L["Made an hour played"], "text")
  y = y + 52
  -- a bar a day
  local srcName
  for _, s in ipairs(LE.IN) do if s[1] == src then srcName = L[s[2]] end end
  local word = st.bday and dayText(cnt[1]) or span == 1 and L["Today"] or L("Last %d days", span)
  c:Card(x0, y, W, 208, { under = true })
  c:Text(x0 + 13, y + 11, W * 0.6, srcName and L["Made each day"] .. ": " .. srcName or L["Made each day"], 14, "accent")
  c:Text(x0 + W - 13, y + 12, W * 0.38, word, 12, "dim", { right = true })
  bars(c, x0 + 10, y + 34, W - 20, 142, shown, { l = l, one = one, src = src, sel = st.bday, pick = function(d) if st.bday == d[1] then st.bday = nil else st.bday = d[1] end HB.Refresh() end,
    label = function(d, i) if #shown <= 7 then return HB.DayName(d[1]) end return (#shown - i) % 5 == 0 and tostring(tonumber(d[1]:sub(9, 10)) or "") or "" end })
  local kx = x0 + 13
  for _, p in ipairs(parts(l, one, cnt, src)) do
    if p[1] > 0 then
      local text = p[3] .. "  " .. m(p[1])
      local fs = c:Text(kx + 14, y + 185, 0, text, 12, "dim")
      local tw = fs:GetStringWidth() or 60
      if Q.Secret(tw) then tw = 60 end
      if kx + 14 + tw > x0 + W - 8 then fs:SetText("") break end
      c:Rect(kx, y + 187, 9, 9, p[2])
      kx = kx + tw + 28
    end
  end
  y = y + 218
  -- where it came from, where it went
  local function sums(list, side)
    local out, top = {}, 1
    for _, s in ipairs(list) do
      local v = 0
      for _, p in ipairs(who) do for _, d in ipairs(cnt) do v = v + LE.Sum(p.e, d[1], side, s[1]) end end
      out[#out + 1] = { s[1], L[s[2]], v }; top = max(top, v)
    end
    return out, top
  end
  local hw = floor((W - 12) / 2)
  local H = 38 + #LE.OUT * 22 + 8
  c:Card(x0, y, hw, H, { under = true }); c:Card(x0 + hw + 12, y, hw, H, { under = true })
  c:Text(x0 + 13, y + 11, hw * 0.6, L["Where it came from"], 14, "accent"); c:Text(x0 + hw + 25, y + 11, hw - 26, L["Where it went"], 14, "accent")
  local a, ta = sums(LE.IN, "i")
  for i, e in ipairs(a) do
    local yy = y + 36 + (i - 1) * 28
    c:Card(x0 + 6, yy, hw - 12, 26, { flat = src ~= e[1], sel = src == e[1], fn = set(function() if st.bsrc == e[1] then st.bsrc = nil else st.bsrc = e[1] end end), tip = { e[2], src == e[1] and L["Click: everything again"] or L["Click: only this"] } })
    c:Text(x0 + 13, yy + 7, 104, e[2], 12, "text")
    c:Bar(x0 + 120, yy + 9, max(10, hw - 120 - 76), e[3] / ta, 8, SRC[e[1]])
    c:Text(x0 + hw - 12, yy + 7, 62, m(e[3]), 12, "text", { right = true })
  end
  local b, tb = sums(LE.OUT, "o")
  local x1 = x0 + hw + 12
  for i, e in ipairs(b) do
    local yy = y + 36 + (i - 1) * 22
    c:Text(x1 + 13, yy + 5, 132, e[2], 12, "dim")
    c:Bar(x1 + 148, yy + 7, max(10, hw - 148 - 76), e[3] / tb, 8, COST)
    c:Text(x1 + hw - 12, yy + 5, 62, m(e[3]), 12, "text", { right = true })
  end
  y = y + H + 10
  -- every entry
  local days1, rows = {}, {}
  for _, d in ipairs(cnt) do days1[d[1]] = true end
  for _, p in ipairs(who) do
    for _, e in ipairs(type(p.e.log) == "table" and p.e.log or {}) do
      if type(e) == "table" and type(e[1]) == "number" and type(e[3]) == "number" and days1[LE.Day(e[1])] and (not src or e[2] == src and e[3] > 0) then rows[#rows + 1] = { e, p } end
    end
  end
  table.sort(rows, function(r, s) if r[1][1] ~= s[1][1] then return r[1][1] > s[1][1] end if r[2].key ~= s[2].key then return r[2].key < s[2].key end return r[1][3] > s[1][3] end)
  local n = min(#rows, st.bmore or 12)
  local LH = 40 + max(1, n) * 24 + (#rows > n and 34 or 4)
  c:Card(x0, y, W, LH, { under = true })
  c:Text(x0 + 13, y + 11, W * 0.7, (one and one.e.name .. ": " or "") .. (srcName or L["Everything"]) .. ", " .. word, 14, "accent")
  c:Text(x0 + W - 13, y + 12, W * 0.28, L["Newest first"], 12, "dim", { right = true })
  local ry = y + 38
  for i = 1, n do
    local e, p = rows[i][1], rows[i][2]
    c:Rect(x0 + 13, ry - 3, W - 26, 1, "line")
    local text = what(e)
    c:Card(x0 + 8, ry - 2, W - 16, 23, { flat = true, tip = { text, when(e[1]) .. ", " .. p.e.name } })
    c:Text(x0 + 13, ry + 4, 128, when(e[1]), 12, "dim")
    c:Text(x0 + 145, ry + 4, 86, p.e.name, 12, p.color)
    c:Text(x0 + 236, ry + 4, W - 236 - 92, text, 12, "text")
    c:Text(x0 + W - 13, ry + 4, 76, signed(e[3]), 12, e[3] < 0 and RED or GREEN, { right = true })
    ry = ry + 24
  end
  -- (the sums know more than the list)
  local cut = false
  for _, p in ipairs(who) do if type(p.e.log) == "table" and #p.e.log >= LE.LOG then cut = true end end
  if cut and n == #rows then c:Text(x0 + 13, y + LH + 6, W - 26, L("The list keeps the last %d entries of a character, the sums count everything.", LE.LOG), 12, "dim", { wrap = true }); y = y + 24 end
  if n == 0 then c:Text(x0 + 13, ry + 2, W - 26, started(l) and L["Nothing here for this pick."] or L["Counted from today on."], 12, "dim") end
  if #rows > n then c:Button(x0 + 13, ry + 3, 0, 24, L("Show more (%d)", #rows - n), set(function() st.bmore = n + 30 end)) end
  y = y + LH + 8
  return max(y, ny)
end
