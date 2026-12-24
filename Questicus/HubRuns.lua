-- "Your runs" on the Dungeons page (user 2026-12-24, design A of three): lines with columns you can sort by, and a run that folds open under
-- its line - always the same height, whatever is in it: "if the lists exceed what can been seen allow scrolling, ones on the right with other
-- players scroll left and right for the items ... limit each player to two rows of items ... my items scroll up and down ... same goes for
-- boss lists, all drop downs for each dungeon should be the same size." Runs.lua writes the runs down, RunMoney.lua counts what they brought.
local Q = Questicus
local L = Q.L
local T, HB = Q.T, Q.Hub
local K = T.Kit
local R = Q.Runs
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

-- the height of an open run
local FOLD = 318
HB.FOLD = FOLD
local HEAD, FOOT = 34, 12
local LOOT = { 0.66, 0.45, 0.24 }
local XPC = { 0.78, 0.61, 1 }

local function St() return HB.St("dungeons") end
local function big(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
local function stamp(f, t) return date and t and date(f, t) or "" end

-- ------------------------------------------------------------------ what is in a run
-- seconds it took
local function long(r) return max(0, r.done or ((r.ended or r.seen or r.start or 0) - (r.start or 0))) end
local function killed(r) local n = 0; for _ in pairs(r.kills or {}) do n = n + 1 end return n end
-- money in an hour; nil: too short to say
local function hourly(r) local t = long(r); return t >= 60 and floor(R.Earned(r) * 3600 / t) or nil end
-- names are kept in small letters: as the boss list writes them, else every word with a capital
local SMALL = { ["the"] = true, ["of"] = true, ["and"] = true, ["in"] = true }
local function bossList(r) local e = Q.Dungeons.EntryOf(r.area, r.wing); return e and Q.Bosses and Q.Bosses:List(e) or {} end
local function bossName(k, list)
  for _, b in ipairs(list) do if b.name:lower() == k then return b.name end end
  local n = 0
  return (k:gsub("[^%s%-]+", function(w) n = n + 1; if n > 1 and SMALL[w] then return w end return (w:gsub("^%l", string.upper)) end))
end
-- killed in their order, then those who were left alive -> { { name, t, gap }, ... }
function R.BossLines(r)
  local list, out = bossList(r), {}
  for k, v in pairs(r.kills or {}) do out[#out + 1] = { name = bossName(k, list), t = type(v) == "table" and v.t or 0 } end
  table.sort(out, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.name < b.name end)
  local last = 0
  for _, x in ipairs(out) do x.gap = x.t - last; last = x.t end
  if #out > 0 then
    for _, b in ipairs(list) do if not b.extra and not (r.kills or {})[b.name:lower()] then out[#out + 1] = { name = b.name } end end
  end
  return out
end
local function short(n) return Q.Party and Q.Party.Short(n) or n end
local function quality(l)
  local q = select(3, Q.GetItemInfo(l.link or l.id)) or (Q.Data.db and Q.Data:Item(l.id) or {})[2]
  return type(q) == "number" and not Q.Secret(q) and q or 1
end
-- your loot, best first, and what the others got: { { who, list }, ... }, the most first
function R.LootBy(r)
  local full = Q.UnitName and Q.UnitName("player")
  -- (somebody else can have your first name: with a surname only the whole name counts)
  local function own(n) return n == full or type(n) == "string" and not n:find("[%s%-]") and n == short(full) end
  local mine, by, others = {}, {}, {}
  for i, l in ipairs(r.loot or {}) do
    if l.id then
      local x = { l = l, q = quality(l), i = i }
      local who = l.who or "?"
      if own(l.who) then mine[#mine + 1] = x
      else
        if not by[who] then by[who] = { who = short(who) or "?", full = who, list = {} }; others[#others + 1] = by[who] end
        table.insert(by[who].list, x)
      end
    end
  end
  local function best(a, b) if a.q ~= b.q then return a.q > b.q end return a.i < b.i end
  table.sort(mine, best)
  for _, o in ipairs(others) do table.sort(o.list, best) end
  table.sort(others, function(a, b) if #a.list ~= #b.list then return #a.list > #b.list end return tostring(a.full) < tostring(b.full) end)
  return mine, others
end

-- ------------------------------------------------------------------ sorting
local KEY = {
  name = function(r) return (r.name or ""):lower() end, date = function(r) return r.start or 0 end, time = long, money = function(r) return R.Earned(r) end,
  hour = function(r) return hourly(r) or -1 end, xp = function(r) return r.xp or 0 end,
  boss = function(r) local n = killed(r); return n / max(1, n, r.bosses or 0) + n / 1000 end,
}
-- the runs as the page shows them: only one dungeon's if you came from there, sorted by the heading you clicked
function HB.RunList()
  local st, out = St(), {}
  for i, r in ipairs(R.store()) do if not st.runArea or r.area == st.runArea then out[#out + 1] = { r = r, i = i } end end
  local f, up = KEY[st.runSort or "date"] or KEY.date, st.runUp == true
  for _, x in ipairs(out) do x.k = f(x.r) end
  table.sort(out, function(a, b) if a.k ~= b.k then if up then return a.k < b.k end return a.k > b.k end return a.i < b.i end)
  for i, x in ipairs(out) do out[i] = x.r end
  return out
end
local function sortBy(k)
  local st = St()
  -- (the name from A, all others from the most)
  if (st.runSort or "date") == k then st.runUp = not st.runUp else st.runSort, st.runUp = k, k == "name" end
  HB.canvasTop(); HB.Refresh()
end

-- ------------------------------------------------------------------ an open run
-- what was scrolled: tops of the lists; x = by player
local function tops() local st = St(); if not st.runTop then st.runTop = { boss = 0, mine = 0, who = 0, x = {} } end return st.runTop end
-- the wheel over a list: d lines on, never past its end. It has no wheel of its own when all of it is there: the page's then.
local function roll(c, x, y, w, h, t, k, most, over)
  if most <= 0 then return end
  c:Wheel(x, y, w, h, function(d)
    local v = max(0, min(most, (t[k] or 0) - d))
    if v ~= t[k] then t[k] = v; HB.Refresh() end
  end, over)
end
-- the thin mark beside a list (under it: flat) that shows where you are
local function mark(c, x, y, len, all, fit, top, flat)
  if all <= fit then return end
  local s = max(10, floor(len * fit / all))
  local at = floor((len - s) * top / max(1, all - fit) + 0.5)
  if flat then c:Rect(x, y, len, 2, "line", 0.8); c:Rect(x + at, y, s, 2, "accent", 0.9)
  else c:Rect(x, y, 2, len, "line", 0.8); c:Rect(x, y + at, 2, s, "accent", 0.9) end
end
local function title(c, x, y, w, text, note)
  c:Text(x, y, note and note ~= "" and w * 0.62 or w, text, 13, "gold")
  if note and note ~= "" then c:Text(x + w, y + 1, w * 0.62, note, 12, "dim", { right = true }) end
end
-- an item's icon with its tooltip
local function itemAt(c, x, y, s, l, list, cw)
  local _, icon, q, there = K.ItemLook(l.id)
  if not there then HB.loading = true end
  c:Card(x, y, cw or s, s, { flat = true, item = l.id, link = l.link, tip = { l.boss and L("Drops from %s", bossName(l.boss, list)) or false } })
  c:Icon(x + 1, y + 1, s - 2, icon, q)
  return q
end
local function many(l) return (l.n or 1) > 1 and " x" .. l.n or "" end

local function fold(c, x, y, w, r)
  local t = tops()
  c:Card(x, y, w, FOLD, { under = true, fill = "bg", line = "accent" })
  local list = bossList(r)
  local bw, rw, gap = floor(w * 0.285), floor(w * 0.245), 18
  local x1, x3 = x + 12, x + w - 12 - rw
  local x2 = x1 + bw + gap
  local mw = x3 - gap - x2
  local top, bottom = y + HEAD, y + FOLD - FOOT
  -- the bosses
  local bs = R.BossLines(r)
  title(c, x1, y + 11, bw, L["Bosses"], L("%d of %d", killed(r), max(killed(r), r.bosses or 0)))
  if #bs == 0 then c:Text(x1, top, bw, L["No boss was killed."], 12, "dim", { wrap = true }) end
  local rh = 24
  local fit = floor((bottom - top) / rh)
  t.boss = max(0, min(t.boss, #bs - fit))
  for i = 1, min(fit, #bs - t.boss) do
    local b = bs[i + t.boss]
    local yy = top + (i - 1) * rh
    if b.t then
      c:Card(x1 - 4, yy - 1, bw, rh - 1, { flat = true, tip = { b.name, L("Killed %s after you went in", R.Clock(b.t)), L("%s after the one before", R.Clock(b.gap)) } })
      c:Text(x1 + 48, yy + 4, 48, R.Clock(b.t), 12, "dim", { right = true })
      c:Text(x1 + 56, yy + 4, bw - 56 - 56, b.name, 12, "text")
      c:Text(x1 + bw - 8, yy + 4, 46, "+" .. R.Clock(b.gap), 12, "dim", { right = true })
    else
      c:Text(x1 + 48, yy + 4, 48, "-", 12, "dim", { right = true })
      c:Text(x1 + 56, yy + 4, bw - 64, b.name, 12, "dim")
    end
  end
  mark(c, x1 + bw - 2, top, fit * rh - 4, #bs, fit, t.boss)
  roll(c, x1 - 4, top, bw + 4, bottom - top, t, "boss", #bs - fit)
  -- your loot
  local mine, others = R.LootBy(r)
  title(c, x2, y + 11, mw, L["Your loot"], HB.Items(#mine))
  if #mine == 0 then c:Text(x2, top, mw, L["Nothing green or better."], 12, "dim", { wrap = true }) end
  local cols = mw >= 290 and 2 or 1
  local cw = floor((mw - 6) / cols)
  local ih = 30
  fit = floor((bottom - top) / ih)
  local rows = ceil(#mine / cols)
  t.mine = max(0, min(t.mine, rows - fit))
  for i = 1, min(fit * cols, #mine - t.mine * cols) do
    local l = mine[i + t.mine * cols].l
    local cx, yy = x2 + (i - 1) % cols * cw, top + floor((i - 1) / cols) * ih
    local q = itemAt(c, cx, yy, 26, l, list, cw - 6)
    -- (a long name on two lines)
    local fs, high = c:Text(cx + 33, yy + 6, cw - 41, (type(l.link) == "string" and l.link:match("%[(.-)%]") or (K.ItemLook(l.id))) .. many(l), 12, q, { wrap = true, lines = 2 })
    if type(high) == "number" and not Q.Secret(high) and high > 20 then
      fs:SetSpacing(0)
      fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", c.body, "TOPLEFT", cx + 33, -(yy - 1))
    end
  end
  mark(c, x2 + mw - 2, top, fit * ih - 4, rows, fit, t.mine)
  roll(c, x2, top, mw, bottom - top, t, "mine", rows - fit)
  -- the money
  local inc = R.Income(r)
  title(c, x3, y + 11, rw, L["Money"], R.Money(inc.total))
  local yy = top
  local parts = { { L["Coins"], inc.coins, "gold" }, { L["Loot"], inc.junk + inc.items, LOOT }, { L["Quest rewards"], inc.quest, "good" }, { L["Trades"], inc.trade, "accent" } }
  local px, n = x3, 0
  if inc.total > 0 then
    for _, p in ipairs(parts) do
      if p[2] > 0 then
        local s = max(2, floor(rw * p[2] / inc.total))
        s = min(s, x3 + rw - px)
        c:Rect(px, yy, max(1, s - 1), 7, p[3], 1); px = px + s
      end
    end
  else c:Rect(x3, yy, rw, 7, "line", 0.8) end
  c:Card(x3 - 3, yy - 3, rw + 6, 13, { flat = true, tip = function() return R.IncomeTip(r) end })
  yy = yy + 14
  for _, p in ipairs(parts) do
    if p[2] > 0 then
      c:Rect(x3, yy + n * 16 + 4, 6, 6, p[3], 1)
      c:Text(x3 + 11, yy + n * 16, rw * 0.55, p[1], 12, "dim")
      c:Text(x3 + rw, yy + n * 16, rw * 0.45, R.Money(p[2]), 12, "text", { right = true })
      n = n + 1
    end
  end
  yy = yy + max(1, n) * 16 + 8
  -- what the others got: at most two rows of icons for each; more of them: the wheel, left and right
  local all = 0
  for _, o in ipairs(others) do all = all + #o.list end
  title(c, x3, yy, rw, L["The others"], HB.Items(all))
  yy = yy + 23
  if #others == 0 then c:Text(x3, yy, rw, L["Nothing green or better."], 12, "dim", { wrap = true }) return end
  -- (a box of its own round each player, user 2026-12-24: "can we seperate these a bit better, maybe a border for each player?")
  local nw, s, g, pad = 55, 19, 3, 5
  local bx, bw3 = x3 - 4, rw - 1
  local per = max(1, floor((rw - nw - 5 - pad + g) / (s + g)))
  local function high(o) return (#o.list > per and 2 or 1) * (s + g) - g + (#o.list > per * 2 and 5 or 0) + pad * 2 + 5 end
  -- (how many fit, from the last one up: so far can you scroll)
  local room, last, h = bottom - yy, #others, 0
  for i = #others, 1, -1 do h = h + high(others[i]); if h - 5 > room then break end; last = i end
  last = min(last, #others)
  t.who = max(0, min(t.who, last - 1))
  roll(c, x3 - 4, yy, rw + 4, room, t, "who", last - 1)
  local py, seen = yy, 0
  for i = t.who + 1, #others do
    local o = others[i]
    local ho = high(o)
    if py + ho - 5 > bottom then break end
    seen = seen + 1
    local wide = max(per, ceil(#o.list / 2))
    local off = max(0, min(t.x[o.full] or 0, wide - per))
    t.x[o.full] = off
    c:Card(bx, py, bw3, ho - 5)
    py = py + pad
    c:Card(x3 - 1, py, nw - 2, s, { flat = true, tip = { o.full, HB.Items(#o.list), #o.list > per * 2 and L["Mouse wheel over the items: left and right"] or false } })
    c:Text(x3 + 2, py + 3, nw - 5, o.who, 12, "text")
    for j, x_ in ipairs(o.list) do
      -- (one row while they fit in one; else down, then right)
      local col, row
      if #o.list <= per then col, row = j - 1, 0 else col, row = floor((j - 1) / 2) - off, (j - 1) % 2 end
      if #o.list > per and #o.list <= per * 2 then col, row = (j - 1) % per, floor((j - 1) / per) end
      if col >= 0 and col < per then itemAt(c, x3 + nw + col * (s + g), py + row * (s + g), s, x_.l, list) end
    end
    if #o.list > per * 2 then
      mark(c, x3 + nw, py + 2 * (s + g), per * (s + g) - g, wide, per, off, true)
      roll(c, x3 + nw, py, per * (s + g), 2 * (s + g) + 3, t.x, o.full, wide - per, true)
    end
    py = py - pad + ho
  end
  mark(c, x3 + rw - 1, yy, room - 4, #others, seen, t.who)
end

-- ------------------------------------------------------------------ the page
local function open(r)
  local st = St()
  if st.runOpen == r then st.runOpen = nil else st.runOpen = r end
  st.runTop = nil
  HB.Refresh()
  -- (all of what opened is on the screen)
  local c = HB.Canvas()
  local at, vh, v = st.runY, c.scroll:GetHeight(), c.scroll:GetVerticalScroll() or 0
  if st.runOpen and at and type(vh) == "number" then
    if at < v or FOLD + 40 > vh then HB.ScrollTo(at) elseif at + 40 + FOLD > v + vh then HB.ScrollTo(at + 46 + FOLD - vh) end
  end
end
HB.OpenRun = open
function HB.RunsPage(c, w, y)
  local st = St()
  local l = HB.RunList()
  st.runY = nil
  if #l == 0 and not st.runArea then
    local _, h = c:Text(0, y, w, L["No runs yet: Questicus writes one down each time you go into a dungeon - its time, gold, XP and loot."], 13, "dim", { wrap = true })
    return y + h
  end
  -- all of them together
  local tt, mm, xx = 0, 0, 0
  for _, r in ipairs(l) do tt = tt + long(r); mm = mm + R.Earned(r); xx = xx + (r.xp or 0) end
  local x = 0
  local function sum(text, color) local fs = c:Text(x, y + 3, 0, text, 12, color); local fw = fs:GetStringWidth(); x = x + (type(fw) == "number" and not Q.Secret(fw) and fw or 70) + 18 end
  sum(#l == 1 and L["1 run"] or L("%d runs", #l), "text"); sum(R.Clock(tt), "text"); sum(R.Money(mm), "gold"); sum(big(xx) .. " " .. L["XP"], XPC)
  if st.runArea then
    c:Button(w, y - 2, 0, 22, L["All dungeons"], function() st.runArea = nil; HB.canvasTop(); HB.Refresh() end, { right = true })
    local av = l[1] and R:Averages(st.runArea, l[1].wing or false)
    -- (a dungeon with wings: nothing is usual for all of them)
    for _, r in ipairs(l) do if (r.wing or false) ~= (l[1].wing or false) then av = nil end end
    if av and av.time then c:Text(x, y + 3, max(40, w - x - 130), L("usually %s", R.Clock(av.time)), 12, "dim") end
  end
  y = y + 26
  -- the headings
  local X = { boss = w - 12, xp = w - 160, hour = w - 238, money = w - 316, time = w - 394, date = w - 562 }
  local by = st.runSort or "date"
  local function heading(k, text, x0, x1, right)
    local on = by == k
    c:Card(x0, y, x1 - x0, 20, { flat = true, fn = function() sortBy(k) end, tip = { L["Click to sort by it, click again to turn it round"] } })
    c:Text(right and x1 - 2 or x0 + 2, y + 3, x1 - x0 - 4, text, 12, on and "accent" or "dim", { right = right })
    if on then c:Rect(x0, st.runUp and y or y + 19, x1 - x0, 1, "accent", 0.8) end
  end
  heading("name", L["Dungeon"], 28, X.date - 8); heading("date", L["Date"], X.date - 2, X.date + 98)
  heading("time", L["Time"], X.time - 64, X.time + 2, true); heading("money", L["Money"], X.money - 72, X.money + 2, true)
  heading("hour", L["Per hour"], X.hour - 72, X.hour + 2, true); heading("xp", L["XP"], X.xp - 72, X.xp + 2, true); heading("boss", L["Bosses"], X.boss - 134, X.boss + 2, true)
  y = y + 25
  for _, r in ipairs(l) do
    local on = st.runOpen == r
    if on then st.runY = y end
    local nb = killed(r)
    local all = max(nb, r.bosses or 0)
    local h = hourly(r)
    -- (nobody died in there: faint)
    local k = nb == 0 and "dim" or nil
    c:Card(0, y, w, 38, { sel = on, fn = function() open(r) end, tip = { r.name or "?", stamp("%Y-%m-%d %H:%M", r.start), r.level and L("level %d", r.level) or false, on and L["Click: fold it up"] or L["Click: its bosses and loot"] } })
    c:Text(12, y + 10, 14, on and "-" or "+", 14, "accent")
    c:Text(30, y + 12, X.date - 40, r.name or "?", 13, k or "gold")
    c:Text(X.date, y + 12, 104, stamp("%b %d, %H:%M", r.start), 12, "dim")
    c:Text(X.time, y + 12, 66, R.Clock(long(r)), 12, k or "text", { right = true })
    -- (the mouse over the money: where it comes from)
    c:Card(X.money - 72, y + 6, 76, 26, { flat = true, fn = function() open(r) end, tip = function() return R.IncomeTip(r) end })
    c:Text(X.money, y + 12, 72, R.Money(R.Earned(r)), 12, k or "gold", { right = true })
    c:Text(X.hour, y + 12, 72, h and R.Money(h) or "-", 12, "dim", { right = true })
    c:Text(X.xp, y + 12, 72, (r.xp or 0) > 0 and big(r.xp) or "-", 12, k or XPC, { right = true })
    local bx, bl = X.boss - 134, 78
    if all > 0 then
      local s = bl / all
      for i = 1, all do c:Rect(bx + (i - 1) * s, y + 17, max(1, s - (all > 16 and 1 or 2)), 5, i <= nb and "accent" or "line", 1) end
    end
    c:Text(X.boss, y + 12, 52, L("%d of %d", nb, all), 12, k or "text", { right = true })
    y = y + 39
    if on then fold(c, 0, y, w, r); y = y + FOLD end
    y = y + 5
  end
  return y
end

-- ------------------------------------------------------------------ from elsewhere
-- one run, opened (the boss page, chat commands)
function R:ShowRun(run)
  local st = St()
  st.runArea, st.runOpen = nil, nil
  HB.Show("dungeons", "runs")
  if run then open(run) end
end
-- the runs of one dungeon, or all
function R:ShowHistory(area)
  local st = St()
  st.runArea, st.runOpen = area, nil
  HB.Show("dungeons", { runs = true })
  HB.canvasTop()
  return HB.RunList()
end
Q:Command("runs", "your dungeon runs: times, gold, XP, loot and averages", function() R:ShowHistory() end)
