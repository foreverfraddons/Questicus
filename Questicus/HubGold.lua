-- The big window's Economics page, its first two tabs (user 2026-12-26: "B & C for economy", "change name of economy tab to Economics"):
-- everything at a glance - your gold day by day, what your bags hold, prices that moved, the best ways now - and saving for something with a
-- plan of your own. Posts, crafting and the auction house: HubNews.lua. The places to farm: Grind.lua, HubFarm.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local HB = Q.Hub
local GR = Q.Grind
local PG = Q.ProfGuide
local FP = Q.FarmPage
local NW = Q.Feeds
local E = NW.Eco
local K = T.Kit
local floor, max, min = math.floor, math.max, math.min
local ICONS = "Interface\\Icons\\"
local GREEN, RED, ORANGE, BLUE = { 0.25, 1, 0.35 }, { 1, 0.38, 0.32 }, { 1, 0.62, 0.25 }, { 0.44, 0.66, 0.85 }

-- ------------------------------------------------------------------ your gold, day by day
-- Q.char.purse = { ["2026-12-26"] = copper }: what you had last that day, 30 days back. Written from the first day with this version on
local PU = {}
Q.Purse = PU
local DAY = 86400
-- (counted from noon: the days the clock changes are an hour longer or shorter)
local function stamp(back)
  if not (date and time) then return "0" end
  local d = date("*t")
  return date("%Y-%m-%d", time({ year = d.year, month = d.month, day = d.day, hour = 12 }) - (back or 0) * DAY)
end
function PU.Now()
  local ok, m = pcall(GetMoney or function() end)
  return ok and not Q.Secret(m) and tonumber(m) or nil
end
function PU.Note()
  local m = PU.Now()
  if not (m and Q.char) then return end
  if type(Q.char.purse) ~= "table" then Q.char.purse = {} end
  local p, d = Q.char.purse, stamp(0)
  if not p[d] then
    -- (the newest one stays, however old: what you had when you were here last)
    local old, last = stamp(30), nil
    for k in pairs(p) do if type(k) == "string" and (not last or k > last) then last = k end end
    for k in pairs(p) do if type(k) ~= "string" or k < old and k ~= last then p[k] = nil end end
  end
  p[d] = m
end
-- the last n days, today last: { { day, copper or false (nothing known yet) }, ... } - a day you weren't on: as the one before
function PU.Days(n)
  local p, out, last = type(Q.char.purse) == "table" and Q.char.purse or {}, {}, false
  local first = stamp(n - 1)
  local at
  for k, v in pairs(p) do if type(k) == "string" and k < first and (not at or k > at) and type(v) == "number" then at, last = k, v end end
  for back = n - 1, 0, -1 do
    local d = stamp(back)
    if type(p[d]) == "number" then last = p[d] end
    out[#out + 1] = { d, last, back = back }
  end
  return out
end
Q:On("PLAYER_MONEY", function() PU.Note(); if HB.Shown("eco") then HB.Soon(0.5) end end)
Q:On("PLAYER_ENTERING_WORLD", function() Q.After(2, PU.Note) end)

-- ------------------------------------------------------------------ the ways to make gold
local cache = {}
local function kept(key, sec, fn)
  local e, now = cache[key], GetTime and GetTime() or 0
  if e and now - e[1] < sec and now >= e[1] then return e[2] end
  local v = fn()
  cache[key] = { now, v }
  return v
end
function E.Forget() cache = {} end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "QC_QUESTS_CHANGED", "QC_GRIND_LIST", "TRADE_SKILL_LIST_UPDATE" }) do Q:On(e, function() cache = {} end) end
-- (you scanned: the new prices everywhere, the watched ones written down)
Q:On("AUCTION_HOUSE_CLOSED", function()
  Q.After(1, function()
    if not (Q.char and D:Ready()) then return end
    PG.Forget(); cache = {}
    for _, id in ipairs(NW.Watch()) do local p, how = PG.Price(id); if how == "auction" then E.note(id, p) end end
    GR.stamp = nil                         -- (what the places pay: worked out again when somebody looks)
    if HB.Shown("eco") or HB.Shown("farm") then HB.Soon() end
  end)
end)
-- what your bags hold worth more in the auction house: { list, copper in all }
local function bagGain() return kept("bags", 10, function() local l, sum = NW.BagGain(); return { l, sum } end) end
local function logMoney()
  return kept("quests", 10, function()
    local sum, n = 0, 0
    for id in pairs(Q.Quests.log or {}) do local m = Q.Quests:Info(id) and Q.Quests.RewardMoney(id) or 0; if m > 0 then sum, n = sum + m, n + 1 end end
    return { sum, n }
  end)
end
-- { key, kind, icon, title, sub, text, parts = { { word, copper }, ... }, coin, vendor, auction (an hour, or once), once, word (the button), go }
function E.Ways()
  local out = {}
  local g = GR.On()
  for i, s in ipairs(GR.pool or GR.list or {}) do
    if s.mobs and not s.out and not s.many and s.pay and s.cph >= 1 then
      local on = GR.Same(g, s)
      out[#out + 1] = { key = "p" .. FP.Key(s), kind = "kill", mob = s.mobs[1][1], icon = ICONS .. "INV_Sword_04", title = FP.Name(s), sub = GR.ZoneOf(s) .. ", " .. FP.Away(s), text = L("About %d mobs at %d stops, a loop of %d yards", s.n, #s.stops, floor(s.len + 0.5)),
        coin = s.pay[1], vendor = s.pay[2], auction = s.pay[3], place = s, near = 1 - min(0.75, s.go / 3600), on = on, word = on and L["Stop"] or L["Lead me round it"], go = function() if on then GR.Stop() else GR.Start(s) end end }
    end
  end
  for _, e in ipairs(NW.Feed().eco) do
    if E.farmable(e) and E.fits(e) then
      out[#out + 1] = { key = "e" .. e.id, kind = "post", icon = ICONS .. E.icon(e), title = e.title, sub = L["Players report"], text = e.intro, coin = (e.gold[1] + e.gold[2]) / 2 * 10000, vendor = 0, auction = 0, report = E.goldText(e.gold),
        word = L["Read the post"], go = function() local st = HB.St("eco"); st.tab, st.kind, st.id = "posts", "all", e.id; HB.canvasTop() end }
    end
  end
  -- (the way there comes off the first hour, as in the list of places)
  table.sort(out, function(a, b) local x, y = (a.coin + a.vendor + a.auction) * (a.near or 1), (b.coin + b.vendor + b.auction) * (b.near or 1); if x ~= y then return x > y end return a.key < b.key end)
  -- (the best of each kind stay: five places, three posts)
  local n, hourly = { kill = 0, post = 0 }, {}
  for _, e in ipairs(out) do n[e.kind] = n[e.kind] + 1; if n[e.kind] <= (e.kind == "kill" and 5 or 3) then hourly[#hourly + 1] = e end end
  local once = {}
  local b = bagGain()
  if #b[1] > 0 then
    once[1] = { key = "bags", kind = "sell", icon = ICONS .. "INV_Misc_Bag_08", title = L["Sell what is in your bags"], sub = #b[1] == 1 and L["1 thing worth more than a vendor pays"] or L("%d things worth more than a vendor pays", #b[1]),
      text = L["In the auction house. This is what it brings more than a vendor."], coin = 0, vendor = 0, auction = b[2], once = true, word = L["Show my list"], go = function() HB.St("eco").tab = "market"; HB.canvasTop() end }
  end
  local q = logMoney()
  if q[1] > 0 then
    once[#once + 1] = { key = "quests", kind = "quest", icon = "Interface\\GossipFrame\\AvailableQuestIcon", title = L["Quests with gold"], sub = q[2] == 1 and L["1 in your log"] or L("%d in your log", q[2]), text = L["Their rewards together. You do them anyway."],
      coin = q[1], vendor = 0, auction = 0, once = true, word = L["Your route"], go = function() HB.Show("route") end }
  end
  for i, e in ipairs(kept("craft", 10, function() local l = E.crafts(); return l end)) do
    if i > 2 or e.gain <= 0 then break end
    local nm, icon = K.ItemLook(e.item)
    once[#once + 1] = { key = "c" .. e.spell, kind = "craft", icon = icon, title = nm, sub = L[PG.NAME[e.line]] .. ", " .. L["one craft"], text = L("costs %s, sells for %s", PG.Coin(e.cost) .. (e.guess and "?" or ""), PG.Coin(e.sell) .. (e.unsure and "?" or "")),
      coin = 0, vendor = 0, auction = e.gain, once = true, word = L["Crafting"], go = function() HB.St("eco").tab = "craft"; HB.canvasTop() end }
  end
  table.sort(once, function(a, b2) local x, y = a.coin + a.auction, b2.coin + b2.auction; if x ~= y then return x > y end return a.key < b2.key end)
  return hourly, once
end
local function all(e) return e.coin + e.vendor + e.auction end
local function coinText(v) return GR.Coin(v) end
-- the bar in three colours
local function stack(c, x, y, w, e, most)
  c:Rect(x, y, w, 7, "bg", 1)
  local at = x
  for _, p in ipairs({ { e.coin, "gold" }, { e.vendor, "accent" }, { e.auction, BLUE } }) do
    local pw = most > 0 and floor(w * p[1] / most + 0.5) or 0
    if pw > 0 then c:Rect(at, y, min(pw, x + w - at), 7, p[2], 1); at = at + pw end
  end
end
local function key(c, x, y)
  for _, p in ipairs({ { L["more in the auction house"], BLUE }, { L["at a vendor"], "accent" }, { L["Coins"], "gold" } }) do
    local fs = c:Text(x, y, 0, p[1], 12, "dim", { right = true })
    local tw = fs:GetStringWidth() or 60
    if Q.Secret(tw) then tw = 60 end
    x = x - tw - 14
    c:Rect(x, y + 1, 9, 9, p[2], 1)
    x = x - 12
  end
end
local function doIt(e) return function() e.go(); HB.Soon() end end

-- ------------------------------------------------------------------ everything at a glance
local WEEK = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }
local function dayName(d)
  local y, m, dd = tostring(d):match("(%d+)-(%d+)-(%d+)")
  if not y or not (time and date) then return "" end
  local t = time({ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 })
  local n = tonumber(date("%w", t))
  local g = n and type(CALENDAR_WEEKDAY_NAMES) == "table" and CALENDAR_WEEKDAY_NAMES[n + 1]
  if type(g) == "string" and not Q.Secret(g) then
    -- (the first letters of the game's own word; Chinese and Korean: its last sign says the day)
    local ch = {}
    for s in g:gmatch("[%z\1-\127\194-\244][\128-\191]*") do ch[#ch + 1] = s end
    if (g:byte(1) or 0) >= 227 then return (g:find("요일") and ch[1] or ch[#ch]) or "" end
    return (ch[1] or "") .. (ch[2] or "") .. (Q.GameLang and Q.GameLang() == "enUS" and ch[3] or "")
  end
  return n and WEEK[n + 1] or ""
end
local function purseTile(c, x, y, w, h, st)
  c:Card(x, y, w, h, { under = true })
  local days = PU.Days(7)
  local now = PU.Now()
  if now then days[7][2] = now end
  local at = st.day and days[st.day] and days[st.day][2] and st.day or 7
  c:Text(x + 13, y + 12, w * 0.5, L["Your gold"], 14, "accent")
  c:Text(x + w - 13, y + 13, w * 0.45, at == 7 and L["Today"] or dayName(days[at][1]), 12, "dim", { right = true })
  local v, before = days[at][2], at > 1 and days[at - 1][2]
  local fs = c:Text(x + 13, y + 34, 0, v and PG.Coin(v) or "-", 22, "text")
  if v and before then
    local dv = v - before
    local tw = fs:GetStringWidth() or 80
    if Q.Secret(tw) then tw = 80 end
    c:Text(x + 23 + tw, y + 42, w - tw - 36, L("%s that day", (dv < 0 and "-" or "+") .. PG.Coin(math.abs(dv))), 12, dv < 0 and RED or GREEN)
  end
  local top, known = 1, 0
  for _, d in ipairs(days) do if d[2] then top = max(top, d[2]); known = known + 1 end end
  local bw = (w - 26) / 7
  local room = h - 34 - 34 - 30
  for i, d in ipairs(days) do
    local bh = d[2] and max(3, floor(room * d[2] / top)) or 1
    local bx = x + 13 + (i - 1) * bw
    c:Card(bx, y + 66, bw, h - 74, { flat = true, fn = d[2] and function() st.day = i; HB.Refresh() end or nil, tip = d[2] and { i == 7 and L["Today"] or d[1], PG.Coin(d[2]) } or nil })
    c:Rect(bx + 3, y + h - 28 - bh, bw - 6, bh, i == at and "gold" or d[2] and "accent" or "line", i == at and 1 or 0.55)
    c:Text(bx, y + h - 21, bw, dayName(d[1]), 12, i == at and "text" or "dim", { center = true })
  end
  if known <= 1 then c:Text(x + 13, y + 72, w - 26 - bw, L["Counted from today on."], 12, "dim") end
end
local function moves()
  local out = {}
  for _, id in ipairs(NW.Watch()) do
    local p, how = PG.Price(id)
    if how == "auction" then
      E.note(id, p)
      local ch = NW.Change(id, p)
      out[#out + 1] = { id, p, ch }
    end
  end
  table.sort(out, function(a, b) local x, y = math.abs(a[3] or 0), math.abs(b[3] or 0); if x ~= y then return x > y end return a[1] < b[1] end)
  return out
end
local function lineTile(c, x, y, w, h, title, sub, foot, rows, go)
  c:Card(x, y, w, h, { fn = go })
  c:Text(x + 13, y + 12, w * 0.55, title, 14, "accent")
  c:Text(x + w - 13, y + 13, w * 0.42, sub, 12, "dim", { right = true })
  local ry = y + 38
  for i = 1, min(4, #rows) do
    local r = rows[i]
    local nm, icon, ql, there = K.ItemLook(r[1])
    if not there then HB.loading = true end
    c:Icon(x + 13, ry, 18, icon, ql)
    c:Text(x + 38, ry + 3, w - 38 - 13 - (r[4] and 104 or 62), (r[2] or 1) > 1 and r[2] .. "x " .. nm or nm, 12, ql)
    c:Text(x + w - 13, ry + 3, 56, r[3], 12, r[5] or GREEN, { right = true })
    if r[4] then c:Text(x + w - 63, ry + 3, 52, r[4], 12, "dim", { right = true }) end
    ry = ry + 24
  end
  c:Text(x + 13, #rows == 0 and ry or y + h - 32, w - 26, foot, 12, "dim", { wrap = true, lines = 2 })
end
local function detail(c, x, y, w, e)
  local by = y + 14
  if e.mob then c:Face(x + 12, by - 2, 38, { nid = e.mob, name = D:Name("c" .. e.mob) }, {}) else c:Icon(x + 14, by, 32, e.icon, e.kind ~= "quest" or nil) end
  c:Text(x + 56, by + 1, w - 70, e.title, 14, "gold")
  c:Text(x + 56, by + 20, w - 70, e.sub, 12, "dim"); by = by + 44
  c:Text(x + 14, by, w - 28, e.report and L("%s gold/h", e.report) or coinText(all(e)), 20, "text")
  c:Text(x + w - 14, by + 6, 90, e.once and L["once"] or not e.report and L["an hour"] or "", 12, "dim", { right = true }); by = by + 30
  local _, h = c:Text(x + 14, by, w - 28, e.text or "", 12, "text", { wrap = true, lines = 4 }); by = by + h + 8
  if not e.report then
    for _, p in ipairs({ { L["Coins"], e.coin }, { L["at a vendor"], e.vendor }, { L["more in the auction house"], e.auction } }) do
      if p[2] >= 1 then c:Text(x + 14, by, w - 100, p[1], 12, "dim"); c:Text(x + w - 14, by, 90, coinText(p[2]), 12, "text", { right = true }); by = by + 19 end
    end
  end
  if e.kind == "post" then by = E.english(c, by, w - 28, x + 14) end
  by = by + 8
  if e.place then c:Button(x + 14, by, w - 28, 26, L["More info"], function() HB.Show("farm", "mobs"); local st = HB.St("farm"); st.place, st.view, st.mob = FP.Key(e.place), "info", nil; HB.canvasTop(); HB.Refresh() end); by = by + 32 end
  c:Button(x + 14, by, w - 28, 28, e.word, doIt(e), { sel = true }); by = by + 40
  c:Card(x, y, w, by - y, { under = true, line = "accent" })
  return by
end
function HB.GoldOverview(c, w, y, st)
  GR.Fresh()
  local hourly, once = E.Ways()
  -- three tiles
  local tw = floor((w - 24) / 3)
  local H = 176
  purseTile(c, 0, y, tw, H, st)
  local b = bagGain()
  local rows = {}
  for i, e in ipairs(b[1]) do rows[i] = { e.id, e.n, "+" .. PG.Coin(e.gain) } end
  lineTile(c, tw + 12, y, tw, H, L["In your bags"], #rows > 0 and L("%s more", PG.Coin(b[2])) or "", #rows > 0 and L["Sell these in the auction house, not to a vendor."] or L["Nothing in them is worth more in the auction house, as far as you've seen prices."], rows,
    function() st.tab = "market"; HB.canvasTop(); HB.Refresh() end)
  rows = {}
  for i, m in ipairs(moves()) do local ch = m[3]; rows[i] = { m[1], 1, ch and ("%+.0f%%"):format(ch) or "", PG.Coin(m[2]), ch and ch < 0 and RED or GREEN } end
  lineTile(c, 2 * (tw + 12), y, w - 2 * (tw + 12), H, L["Prices that moved"], #rows > 0 and L["this week"] or "", #rows > 0 and L["From your own auction house scans."] or L["No prices yet: scan the auction house with EyeKneed or Auctionator."], rows,
    function() st.tab = "market"; HB.canvasTop(); HB.Refresh() end)
  y = y + H + 14
  -- the best ways, and the one you clicked
  local rw = 250
  local lw = w - rw - 12
  local cur
  for _, l in ipairs({ hourly, once }) do for _, e in ipairs(l) do if e.key == st.way then cur = e end end end
  cur = cur or hourly[1] or once[1]
  local yy = y
  local function part(title, l)
    if #l == 0 then return end
    c:Text(0, yy, lw * 0.45, title, 14, "accent")
    if l == hourly or #hourly == 0 then key(c, lw, yy + 1) end
    yy = yy + 24
    local most = 1
    for _, e in ipairs(l) do most = max(most, all(e)) end
    for _, e in ipairs(l) do
      c:Card(0, yy, lw, 40, { sel = e == cur, fn = function() st.way = e.key; HB.Refresh() end, tip = { e.title, e.sub } })
      if e.mob then c:Face(6, yy + 6, 28, { nid = e.mob, name = D:Name("c" .. e.mob) }, {}) else c:Icon(9, yy + 9, 22, e.icon, e.kind ~= "quest" or nil) end
      c:Text(41, yy + 7, lw * 0.5 - 46, e.title, 12, "gold"); c:Text(41, yy + 22, lw * 0.5 - 46, e.sub, 12, "dim")
      stack(c, floor(lw * 0.5), yy + 17, floor(lw * 0.5) - 92, e, most)
      c:Text(lw - 10, yy + 13, 78, e.report and L("%s g", e.report) or coinText(all(e)), 13, "text", { right = true })
      yy = yy + 44
    end
    yy = yy + 10
  end
  part(L["Best for you now, an hour"], hourly)
  part(L["Right away, once"], once)
  if #hourly == 0 and #once == 0 then
    local _, h = c:Text(0, yy, lw, GR.finding and L["Looking for the best places..."] or L["Nothing here right now."], 13, "dim", { wrap = true }); yy = yy + h + 10
  end
  local by = y
  if cur then by = detail(c, w - rw, y, rw, cur) + 10 end
  -- what was closed lately
  local closed
  for _, e in ipairs(NW.Feed().eco) do if e.state == "closed" and not closed then closed = e end end
  if closed then
    c:Card(w - rw, by, rw, 46, { line = RED, fill = { 0.14, 0.09, 0.08 }, tip = { closed.title }, fn = function() st.tab, st.kind, st.id = "posts", "nerf", closed.id; HB.canvasTop(); HB.Refresh() end })
    c:Text(w - rw + 14, by + 8, rw - 28, L("Closed %s:", E.day(closed.date)), 12, RED); c:Text(w - rw + 14, by + 25, rw - 28, closed.title, 12, "text")
    by = by + 54
  end
  return max(yy, by) + 4
end

-- ------------------------------------------------------------------ save for something
-- your next class skills at the trainer: { level, copper }; nil past the last ones
local classID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local function spellName(id)
  local ok, n = pcall(C_Spell and C_Spell.GetSpellName or function() end, id)
  return ok and not Q.Secret(n) and type(n) == "string" and n ~= "" and n or nil
end
-- talents you don't have, by name: their higher ranks stand at the trainer too, but not for you
local function noTalent()
  local out = {}
  for _, t in pairs(D.db.talent or {}) do
    local first = type(t) == "table" and type(t.ranks) == "table" and t.ranks[1]
    if first and #t.ranks == 1 and not PG.Known(first) then local n = spellName(first); if n then out[n] = true end end
  end
  return out
end
local byLevel = {}
Q:On("PLAYER_LEVEL_UP", function() byLevel = {} end)
Q:On("SPELLS_CHANGED", function() byLevel = {} end)
local function skills()
  local cl = Q.player.class
  if not byLevel[cl] then
    local by, seen, not_ = {}, {}, noTalent()
    for npc, t in pairs(D.db.trainer or {}) do
      -- (only your own side's: a mage's teleports differ)
      if t.t == 0 and t.cl == classID[cl] and PG.Ours(npc) then
        for sp, s in pairs(t.s or {}) do if not seen[sp] and not not_[spellName(sp) or ""] then seen[sp] = true; local l = tonumber(s[4]) or 0; by[l] = (by[l] or 0) + (tonumber(s[1]) or 0) end end
      end
    end
    byLevel[cl] = by
  end
  for l = (Q.player.level or 1) + 1, 60 do if (byLevel[cl][l] or 0) > 0 then return l, byLevel[cl][l] end end
end
-- riding you don't have yet: { level, copper }
local function riding()
  local have = (Q.Quests.Skills and Q.Quests.Skills() or {})[762]
  have = not Q.Secret(have) and tonumber(have) or 0
  local lv, cost
  for _, t in pairs(D.db.trainer or {}) do
    if t.t == 1 then
      for _, s in pairs(t.s or {}) do
        local l, m = tonumber(s[4]) or 0, tonumber(s[1]) or 0
        -- (the second kind needs the first: it asks for the riding skill)
        if m > 0 and ((have == 0 and (tonumber(s[2]) or 0) == 0) or (have > 0 and have < 150 and (tonumber(s[2]) or 0) == 762)) and (not lv or l < lv) then lv, cost = l, m end
      end
    end
  end
  return lv, cost
end
-- the materials of a profession up to its next rank: { line, to, copper, guess }
local function profession()
  return kept("prof", 60, function()
    for _, p in ipairs(PG.Mine()) do
      local to = min(300, max(75, math.ceil((p[2] + 1) / 75) * 75))
      if not PG.IsGather(p[1]) and p[2] < 300 then
        local ok, steps = pcall(PG.Route, p[1], p[2], to, PG.Method())
        if ok and type(steps) == "table" and #steps > 0 then
          local sum, guess = 0, false
          for _, m in ipairs(PG.Shopping(p[1], steps)) do
            local miss = max(0, m[2] - (m.have or 0))
            if miss > 0 then local pr, how = PG.Price(m[1]); sum = sum + pr * miss; if how == "guess" then guess = true end end
          end
          if sum > 0 then return { p[1], to, sum, guess } end
        end
      end
    end
    return false
  end)
end
function E.Goals()
  local out = {}
  local l, m = skills()
  if l then out[#out + 1] = { key = "skills", title = L["Your next class skills"], sub = L("At the trainer, level %d", l), cost = m } end
  local p = profession()
  if p then out[#out + 1] = { key = "prof", title = L("%s to %d", L[PG.NAME[p[1]]], p[2]), sub = L["The materials you still need"], cost = p[3], guess = p[4] } end
  local rl, rm = riding()
  if rl then out[#out + 1] = { key = "ride", title = L["Riding"], sub = L("At the trainer, level %d", rl), cost = rm } end
  local own = type(Q.char.save) == "table" and tonumber(Q.char.save.own) or nil
  out[#out + 1] = { key = "own", title = L["Your own goal"], sub = L["As much gold as you like"], cost = own or 0 }
  return out
end
-- the plan: what comes at once first, the rest shared by what you ticked an hour. Returns steps { way, copper, seconds or nil }, what is still missing, seconds in all
function E.Plan(left, picked)
  local steps, sec = {}, 0
  for _, e in ipairs(picked) do
    if e.once and left > 0 then local got = min(left, all(e)); left = left - got; steps[#steps + 1] = { e, got } end
  end
  local rate, n = 0, 0
  for _, e in ipairs(picked) do if not e.once and all(e) > 0 then rate, n = rate + all(e), n + 1 end end
  if left > 0 and n > 0 then
    local share = left / n
    for _, e in ipairs(picked) do
      if not e.once and all(e) > 0 then local s = share / all(e) * 3600; sec = sec + s; steps[#steps + 1] = { e, share, s } end
    end
    left = 0
  end
  return steps, left, sec
end
local function save() if type(Q.char.save) ~= "table" then Q.char.save = {} end return Q.char.save end
function HB.GoldSave(c, w, y, st)
  GR.Fresh()
  local sv = save()
  local goals = E.Goals()
  local goal = goals[1]
  for _, g in ipairs(goals) do if g.key == sv.goal then goal = g end end
  local gw = floor((w - (#goals - 1) * 8) / #goals)
  for i, g in ipairs(goals) do
    local x = (i - 1) * (gw + 8)
    c:Card(x, y, gw, 72, { sel = g == goal, fn = function() sv.goal = g.key; HB.Refresh() end, tip = { g.title, g.sub } })
    c:Text(x + 12, y + 10, gw - 24, g.title, 13, "gold"); c:Text(x + 12, y + 28, gw - 24, g.sub, 12, "dim")
    if g.key == "own" then
      c:Input(x + 12, y + 45, 84, 20, g.cost > 0 and tostring(floor(g.cost / 10000)) or "", function(t)
        -- (1,000 and 1.000 are a thousand; what follows any other point or comma are not whole gold)
        local s = tostring(t):gsub("%s", "")
        while s:find("^%d+[.,]%d%d%d%f[^%d]") do s = s:gsub("^(%d+)[.,](%d%d%d)", "%1%2") end
        local v = tonumber(s:match("^%d+"))
        sv.own = v and v > 0 and min(v, 200000) * 10000 or nil
        sv.goal = "own"; HB.Soon()
      end, { hint = L["Gold"], tip = { L["Your own goal"], L["Type how much gold, then Enter."] } })
      c:Text(x + 102, y + 49, gw - 110, L["Gold"], 12, "dim")
    else c:Text(x + 12, y + 47, gw - 24, PG.Coin(g.cost) .. (g.guess and "?" or ""), 15, "text") end
  end
  y = y + 84
  local have = PU.Now() or 0
  local left = max(0, goal.cost - have)
  -- what you ticked (nothing yet: what comes at once and the best place)
  local hourly, once = E.Ways()
  local l = {}
  for _, e in ipairs(once) do l[#l + 1] = e end
  for _, e in ipairs(hourly) do l[#l + 1] = e end
  local function ticked(e)
    if type(sv.ways) == "table" then return sv.ways[e.key] == true end
    return e.kind == "sell" or e.kind == "quest" or e == hourly[1]
  end
  local picked = {}
  for _, e in ipairs(l) do if ticked(e) then picked[#picked + 1] = e end end
  local steps, short, sec = E.Plan(left, picked)
  local adds = left - short
  -- the bar
  c:Card(0, y, w, 74)
  c:Text(16, y + 12, w * 0.6, goal.title, 15, "gold")
  c:Text(w - 16, y + 13, w * 0.35, goal.cost <= 0 and L["Type how much you want to save."] or left <= 0 and L["You can pay it now"] or L("%s to go", PG.Coin(left)), 13, "text", { right = true })
  c:Rect(16, y + 36, w - 32, 12, "bg", 1)
  if goal.cost > 0 then
    local a = floor((w - 32) * min(1, have / goal.cost))
    local b = floor((w - 32) * min(1, (have + adds) / goal.cost))
    if b > a then c:Rect(16 + a, y + 36, b - a, 12, "accent", 0.5) end
    if a > 0 then c:Rect(16, y + 36, a, 12, "gold", 1) end
  end
  c:Text(16, y + 54, w * 0.4, L("You have %s", PG.Coin(have)), 12, "dim")
  if adds > 0 then c:Text(w - 16, y + 54, w * 0.5, L("Your plan adds %s", PG.Coin(adds)), 12, "dim", { right = true }) end
  y = y + 86
  -- the ways, and the plan
  local rw = 270
  local lw = w - rw - 14
  c:Text(0, y, lw, L["Click what you want to do for it"], 14, "accent")
  local yy = y + 24
  for _, e in ipairs(l) do
    local on = ticked(e)
    c:Card(0, yy, lw, 40, { sel = on, tip = { e.title, e.sub }, fn = function()
      if type(sv.ways) ~= "table" then local t = {}; for _, p in ipairs(picked) do t[p.key] = true end; sv.ways = t end
      sv.ways[e.key] = not on and true or nil
      HB.Refresh()
    end })
    c:Tick(11, yy + 12, on)
    if e.mob then c:Face(34, yy + 6, 28, { nid = e.mob, name = D:Name("c" .. e.mob) }, {}) else c:Icon(37, yy + 9, 22, e.icon, e.kind ~= "quest" or nil) end
    c:Text(68, yy + 7, lw - 190, e.title, 12, "gold"); c:Text(68, yy + 22, lw - 190, e.sub, 12, "dim")
    c:Text(lw - 12, yy + 6, 110, e.report and L("%s g", e.report) or coinText(all(e)), 13, "text", { right = true })
    c:Text(lw - 12, yy + 22, 110, e.once and L["once"] or L["an hour"], 12, "dim", { right = true })
    yy = yy + 44
  end
  if #l == 0 then local _, h = c:Text(0, yy, lw, GR.finding and L["Looking for the best places..."] or L["Nothing here right now."], 13, "dim", { wrap = true }); yy = yy + h + 8 end
  local x, by = w - rw, y + 12
  c:Text(x + 14, by, rw - 28, L["Your plan"], 14, "gold"); by = by + 26
  if left <= 0 then
    local _, h = c:Text(x + 14, by, rw - 28, goal.cost <= 0 and L["Type how much you want to save."] or L["Nothing to do: go and buy it."], 12, "text", { wrap = true }); by = by + h + 10
  elseif #steps == 0 then local _, h = c:Text(x + 14, by, rw - 28, L["Click something on the left."], 12, "dim", { wrap = true }); by = by + h + 10
  else
    for i, s in ipairs(steps) do
      c:Rect(x + 14, by, rw - 28, 1, "line", 0.8)
      c:Text(x + 14, by + 9, 18, tostring(i), 13, "accent")
      c:Text(x + 34, by + 9, rw - 48, s[1].title, 12, "text")
      c:Text(x + 34, by + 25, rw - 48, PG.Coin(s[2]) .. (s[3] and ", " .. FP.Time(s[3]) or ""), 12, "dim")
      by = by + 46
    end
    c:Text(x + 14, by + 4, rw - 28, short > 0 and L("Still %s short", PG.Coin(short)) or sec > 0 and L("About %s of farming", FP.Time(sec)) or L["No farming needed"], 14, "text"); by = by + 28
    c:Button(x + 14, by, rw - 28, 28, steps[1][1].word, doIt(steps[1][1]), { sel = true, tip = { L["Starts with the first line of your plan."] } }); by = by + 38
  end
  c:Card(x, y, rw, by - y + 2, { under = true, line = "accent" })
  return max(yy, by + 8)
end
