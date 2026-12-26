-- The auction house as a market (user 2026-12-26: "like a stock market, shows rise and falls of prices, history of prices, all time highs and lows,
-- predicted rises and falls in the market, highest value investment items, price stabilities"): what every good worth trading cost day by day in
-- your own auction house, its usual price, what it costs in the other houses, and what usually happens next.
-- Where the prices come from: your own scans (ForeverDB's collector, EyeKneed), written down once a day, and MarketData.lua for the days before.
-- Every chance shown was counted by tools/market.py over all auction houses; the study: claude/questicus-auction-market-study-2026-12-26.md.
-- The pages: HubMarket.lua (Auction house) and HubDesk.lua (Trading desk).
local Q = Questicus
local L = Q.L
local D = Q.Data
local MK = {}
Q.Market = MK
local MD = Q.MarketData
local floor, max, min, abs, log, exp, sqrt = math.floor, math.max, math.min, math.abs, math.log, math.exp, math.sqrt
local KEEP = 30                          -- days written down
local OLD = 6                            -- days after which the other houses' prices say nothing any more
MK.CUT = 0.05                            -- the auction house's share
local R = MD.rule

local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end
local function clock() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end
local function today() return floor(clock() / 86400) end
MK.Today = today
local function middle(l) table.sort(l); local n = #l; if n == 0 then return nil end return n % 2 == 1 and l[(n + 1) / 2] or (l[n / 2] + l[n / 2 + 1]) / 2 end

-- ------------------------------------------------------------------ whose auction house
-- "6936|Horde": the realm's number from your own GUID (this game's realms have no name), and your side; nil: not known
function MK.House()
  local side = UnitFactionGroup and UnitFactionGroup("player")
  local guid = Q.UnitGUID("player")
  if Q.Secret(side) or type(side) ~= "string" or type(guid) ~= "string" then return nil end
  local realm = guid:match("^Player%-(%d+)%-")
  return realm and (side == "Horde" or side == "Alliance") and realm .. "|" .. side or nil
end
local function store()
  local key = MK.House()
  if not key or not Q.db then return nil end
  if type(Q.db.market) ~= "table" then Q.db.market = {} end
  local h = Q.db.market[key]
  if type(h) ~= "table" then h = {}; Q.db.market[key] = h end
  if type(h.days) ~= "table" then h.days = {} end
  return h, key
end

-- ------------------------------------------------------------------ the goods: no gear, nothing bound to a player's needs
local good = {}
function MK.IsGood(id)
  local g = good[id]
  if g == nil then
    local r = D.db and D:Item(id)
    local c = r and r[5]
    if not c and C_Item and C_Item.GetItemInfoInstant then local ok, _, _, _, _, _, x = pcall(C_Item.GetItemInfoInstant, id); c = ok and num(x) or nil end
    g = c == 7 or c == 0 or c == 5
    if c or D.db then good[id] = g end
  end
  return g
end

-- ------------------------------------------------------------------ the last scan
-- one good: { min, low (a quarter costs less), med, high (a quarter costs more), number, auctions }
local function fromCollector(after)
  local C = _G.DBCollector
  if type(C) ~= "table" or type(C.LatestAuction) ~= "function" then return nil end
  local house = MK.House()
  local okK, key = pcall(C.AuctionHouseKey or function() end, C)
  if not okK or type(key) ~= "string" or key:match("([^|]*|[^|]*)$") ~= house then return nil end
  local ok, a = pcall(C.LatestAuction, C, key)
  if not ok or type(a) ~= "table" or type(a.items) ~= "table" or not num(a.t) or a.t <= (after or 0) then return nil end
  local out, n = {}, 0
  for id, f in pairs(a.items) do
    if type(id) == "number" and type(f) == "table" and MK.IsGood(id) then
      local lo, med, qty, cnt = num(f[1]), num(f[2]), num(f[3]), num(f[4])
      if lo and lo > 0 and qty and qty > 0 then
        med = med and med > 0 and med or lo
        local a25, a75 = num(f[7]), num(f[8])
        out[id] = { lo, a25 and a25 > 0 and a25 or floor(sqrt(lo * med) + 0.5), med, a75 and a75 > 0 and a75 or med, qty, cnt or 1 }
        n = n + 1
      end
    end
  end
  return n > 0 and { t = a.t, items = out } or nil
end
-- EyeKneed keeps the lowest and the middle price: between them lies the lower quarter, near enough (measured: half of them within 5%).
-- Its houses carry no realm number: only when nobody of yours trades on a second realm of this side
local function eyeHouses()
  local C, seen, side = _G.EyeKneedCollect, {}, UnitFactionGroup and UnitFactionGroup("player")
  if type(C) ~= "table" or Q.Secret(side) then return {} end
  local n, mine = 0, false
  local dbc = _G.DBCollectorData
  for k in pairs(type(dbc) == "table" and type(dbc.ah) == "table" and dbc.ah or {}) do
    local h = type(k) == "string" and k:match("([^|]*|[^|]*)$")
    if h and h:match("|(.*)$") == side then n = n + 1; if h == MK.House() then mine = true end end
  end
  for k in pairs(Q.db and type(Q.db.market) == "table" and Q.db.market or {}) do
    if type(k) == "string" and k:match("|(.*)$") == side and k ~= MK.House() then n = n + 1 end
  end
  if n > (mine and 1 or 0) then return {} end
  for k in pairs(type(C.ahDay) == "table" and C.ahDay or {}) do if type(k) == "string" and ("|" .. k .. "|"):find("|" .. side .. "|", 1, true) then seen[#seen + 1] = k end end
  table.sort(seen)
  return seen, C
end
local function fromEyeKneed(after)
  local at, key = Q.ProfGuide.LastScan()
  if not at or at <= (after or 0) then return nil end
  local ok
  for _, k in ipairs((eyeHouses())) do if k == key then ok = true end end
  local h = ok and _G.EyeKneedCollect.ah[key]
  if not h or type(h.items) ~= "table" then return nil end
  local out, n = {}, 0
  for id, s in pairs(h.items) do
    if type(id) == "number" and type(s) == "table" and MK.IsGood(id) then
      local lo, med, qty = num(s.min), num(s.med), num(s.qty)
      if lo and lo > 0 and qty and qty > 0 then
        med = med and med > 0 and med or lo
        out[id] = { lo, floor(sqrt(lo * med) + 0.5), med, med, qty, num(s.n) or 1 }
        n = n + 1
      end
    end
  end
  return n > 0 and { t = at, items = out } or nil
end
-- the newest scan, taken over: its goods stay with Questicus (the collector's list goes once it was sent), and today's prices are written down
function MK.Take()
  if not (Q.db and D:Ready() and D.db) then return false end
  local h = store()
  if not h then return false end
  local had = num(h.t) or 0
  local s = fromCollector(had) or nil
  local e = fromEyeKneed(max(had, s and s.t + 600 or 0))
  s = e or s
  if not s then return false end
  local snap, line = {}, {}
  for id, v in pairs(s.items) do
    -- (a fifth of what makes it worth trading: a good can grow into it)
    if v[2] * v[5] >= R.worth / 5 then
      snap[#snap + 1] = ("%d:%d:%d:%d:%d:%d:%d"):format(id, v[1], v[2], v[3], v[4], v[5], v[6])
      line[#line + 1] = ("%d:%d:%d"):format(id, v[2], v[5])
    end
  end
  h.t, h.snap = s.t, table.concat(snap, ";")
  local d = floor(s.t / 86400)
  h.days[d] = table.concat(line, ";")
  for k in pairs(h.days) do if type(k) ~= "number" or k <= d - KEEP then h.days[k] = nil end end
  -- (auction houses nobody of yours has opened for a month)
  for k, x in pairs(Q.db.market) do if type(x) ~= "table" or x ~= h and s.t - (tonumber(x.t) or 0) > KEEP * 86400 then Q.db.market[k] = nil end end
  MK.Stale()
  return true
end

-- ------------------------------------------------------------------ the days before
local digit
local function price2(s, i)
  if not digit then digit = {}; for k = 1, #MD.abc do digit[MD.abc:byte(k)] = k - 1 end end
  local a, b = digit[s:byte(i)], digit[s:byte(i + 1)]
  return a and b and exp((a * #MD.abc + b) / MD.pk) or nil
end
local function number1(s, i) local a = digit[s:byte(i)]; return a and max(1, floor(exp(a / MD.qk) - 1 + 0.5)) or 1 end
-- [good] = { [day] = { price, number } }, put together from all of them: your own days win, then the shipped ones, then EyeKneed's
local thin = {}                          -- [good] = true: few auctions when it was shipped
local function shipped(series, pause)
  wipe(thin)
  local house = MK.House()
  local text
  for k, v in pairs(MD.houses) do if house and k:match("([^|]*|[^|]*)$") == house then text = v end end
  if not text then return false end
  local n = 0
  for id, few, s in text:gmatch("(%d+)(%-?)=([^;]*)") do
    id = tonumber(id)
    thin[id] = few == "-" or nil
    local t = series[id]
    if not t then t = {}; series[id] = t end
    for i = 1, #s, 3 do
      local p = s:byte(i) ~= 32 and price2(s, i)
      if p then local d = MD.day0 + (i - 1) / 3; if not t[d] then t[d] = { floor(p + 0.5), number1(s, i + 2) } end end
    end
    n = n + 1
    if n % 20 == 0 then pause() end
  end
  return n > 0
end
local other, otherAt
-- what a good costs in the middle of all the houses; nil: not known, or too old to say anything
function MK.Elsewhere(id)
  local full = _G.ForeverDBFull
  if type(full) == "table" and type(full.ahprice) == "table" and otherAt ~= "full" then other, otherAt = {}, "full" end
  if otherAt == "full" then
    local v = other[id]
    if v == nil then
      local l, t = {}, clock()
      for house, items in pairs(full.ahprice) do
        local e = type(items) == "table" and not tostring(house):find("|Neutral", 1, true) and items[id]
        local y, m, d = tostring(type(e) == "table" and e[1] or ""):match("(%d+)-(%d+)-(%d+)")
        if y and num(e[2]) and e[2] > 0 and time and t - time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }) < 4.5 * 86400 then l[#l + 1] = e[2] end
      end
      v = #l >= 5 and middle(l) or false
      other[id] = v
    end
    if v then return v end
  end
  if today() - (MD.day0 + MD.days - 1) > OLD then return nil end
  if not MK.shippedOther then
    MK.shippedOther = {}
    price2("!!", 1)
    for i, s in MD.others:gmatch("(%d+)=([^;]+)") do MK.shippedOther[tonumber(i)] = price2(s, 1) end
  end
  return MK.shippedOther[id]
end

-- ------------------------------------------------------------------ worked out
-- a good: { id, c = its price now, u = its usual one (nil: too few days), o = elsewhere, e = how far over or under the usual one (a logarithm, like all of
-- these), g = the same against the other houses, x = more or fewer on sale than usual, v = how much it moves from day to day, calm = 0 steady 1 2 wild,
-- d1 / d7 = moved since yesterday / a week (a share), hi, lo, hid, lod (days), a = on sale, n = auctions, m = all of it together in copper,
-- s = { [day] = price }, q = { [day] = number }, first, last (days), z = { min, low, med, high } from your last scan, kind }
local job, dirty, stamp = nil, true, 0
MK.list, MK.by = {}, {}
local function kindOf(d)
  if not d.e then return "none" end
  if d.e < R.buyDev then
    if d.g and d.g < R.buyGap and (d.x or 0) < R.buyFlood then return "buy" end
    return (d.x or 0) > R.flood and "flood" or "fall"
  end
  if d.e > R.sellDev then return d.g and d.g > R.sellGap and d.calm > 0 and "sell" or "high" end
  return d.calm == 0 and "steady" or "none"
end
MK.KindOf = kindOf
-- the middle of the seven days before a day (nil: fewer than three of them)
local function usualAt(s, day)
  local l = {}
  for k = day - 7, day - 1 do if s[k] then l[#l + 1] = log(s[k]) end end
  return #l >= 3 and middle(l) or nil
end
function MK.Usual(d, day) local u = usualAt(d.s, day); return u and exp(u) or nil end
function MK.Measure(id, days, z, now)
  local s, q, l = {}, {}, {}
  for k, v in pairs(days) do if k > now - KEEP and k <= now then s[k], q[k] = v[1], v[2]; l[#l + 1] = k end end
  if #l == 0 then return nil end
  table.sort(l)
  local last = l[#l]
  local d = { id = id, s = s, q = q, first = l[1], last = last, c = s[last], a = q[last], n = z and z[6] or nil, z = z, count = #l }
  d.m = d.c * d.a
  -- (what there was of it on an ordinary day: a good isn't big because it jumped today)
  local sum = 0
  for _, k in ipairs(l) do sum = sum + s[k] * q[k] end
  d.big = sum / #l
  local u = usualAt(s, last)
  if u then
    d.u, d.e = exp(u), log(d.c) - u
    local uq = usualAt(q, last)
    d.x = uq and log(d.a) - uq or 0
  end
  d.o = MK.Elsewhere(id)
  if d.o and d.o > 0 then d.g = log(d.c) - log(d.o) end
  for _, k in ipairs(l) do
    if not d.hi or s[k] > d.hi then d.hi, d.hid = s[k], k end
    if not d.lo or s[k] < d.lo then d.lo, d.lod = s[k], k end
  end
  -- (the last seven changes, from one day seen to the next)
  local ch = {}
  for i = max(2, #l - 7), #l do ch[#ch + 1] = log(s[l[i]] / s[l[i - 1]]) end
  if #ch >= 4 then
    local sum, sq = 0, 0
    for _, v in ipairs(ch) do sum = sum + v end
    for _, v in ipairs(ch) do sq = sq + (v - sum / #ch) ^ 2 end
    d.v = sqrt(sq / (#ch - 1))
  end
  d.calm = not d.v and 1 or d.v <= R.calm and 0 or d.v <= R.wild and 1 or 2
  if s[last - 1] then d.d1 = d.c / s[last - 1] - 1 end
  for k = last - 7, last - 5 do if s[k] then d.d7 = d.c / s[k] - 1 break end end
  -- (some days old: what it was, not what to do today)
  d.age = now - last
  d.kind = d.age > 2 and "old" or kindOf(d)
  return d
end
local function work(pause)
  local series = {}
  local h = store()
  local now = today()
  local z = {}
  if h then
    for _, k in ipairs((function() local l = {}; for k in pairs(h.days) do if type(k) == "number" then l[#l + 1] = k end end table.sort(l); return l end)()) do
      if type(h.days[k]) == "string" then
        for id, p, n in h.days[k]:gmatch("(%d+):(%d+):(%d+)") do
          id, p, n = tonumber(id), tonumber(p), tonumber(n)
          if p > 0 then local t = series[id]; if not t then t = {}; series[id] = t end; t[k] = { p, max(1, n) } end
        end
      end
      pause()
    end
    if type(h.snap) == "string" and type(h.t) == "number" then
      for id, a, b, c, e, n, k in h.snap:gmatch("(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+)") do z[tonumber(id)] = { tonumber(a), tonumber(b), tonumber(c), tonumber(e), tonumber(n), tonumber(k) } end
      pause()
    end
  end
  local ship = shipped(series, pause)
  local eyes, C = eyeHouses()
  for _, key in ipairs(eyes) do
    local n = 0
    for id, l in pairs(type(C.ahDay[key]) == "table" and C.ahDay[key] or {}) do
      if type(id) == "number" and type(l) == "table" and MK.IsGood(id) then
        for _, r in ipairs(l) do
          local k, a, b, q = num(r[1]), num(r[2]), num(r[3]), num(r[4])
          if k and a and a > 0 then
            local t = series[id]; if not t then t = {}; series[id] = t end
            if not t[k] then t[k] = { floor(sqrt(a * (b and b > 0 and b or a)) + 0.5), max(1, q or 1) } end
          end
        end
      end
      n = n + 1
      if n % 60 == 0 then pause() end
    end
  end
  -- the day the house was last seen: a good that wasn't there any more is over, not cheap
  local scan = h and num(h.t) and floor(h.t / 86400) or nil
  local last = max(scan or 0, ship and MD.day0 + MD.days - 1 or 0)
  if last == 0 then for _, t in pairs(series) do for k in pairs(t) do last = max(last, k) end end end
  local list, by, n = {}, {}, 0
  for id, t in pairs(series) do
    local d = MK.Measure(id, t, scan == last and z[id] or nil, now)
    -- (few auctions, or little money in it: its price says nothing. How many auctions is only known from your own scan)
    -- (nor does a thing worth a few copper that stands there at gold for a day)
    if d and d.last >= last - 2 and (d.u or d.c) * d.a >= R.worth / 4 and (d.m >= R.worth or d.count >= 5 and d.m >= R.worth / 2) and (d.n and (d.n >= R.auctions or d.n >= 8 and d.a >= 60) or not d.n and not thin[id]) then list[#list + 1] = d; by[id] = d end
    n = n + 1
    if n % 25 == 0 then pause() end
  end
  table.sort(list, function(a, b) if a.m ~= b.m then return a.m > b.m end return a.id < b.id end)
  -- the biggest sixty together, day by day: the middle of how far each has come since the first day
  local first
  local big = {}
  for i, d in ipairs(list) do first = min(first or d.first, d.first); big[i] = d end
  table.sort(big, function(a, b) if a.big ~= b.big then return a.big > b.big end return a.id < b.id end)
  local index = {}
  if first then
    for k = first, last do
      local l = {}
      for i = 1, min(60, #big) do local d = big[i]; if d.s[first] and d.s[k] then l[#l + 1] = log(d.s[k] / d.s[first]) end end
      if #l >= 10 then index[#index + 1] = { k, exp(middle(l)) } end
    end
  end
  local up, down, low, high = 0, 0, 0, 0
  for _, d in ipairs(list) do
    if d.last == last then
      if (d.d1 or 0) > 0.05 then up = up + 1 elseif (d.d1 or 0) < -0.05 then down = down + 1 end
      if d.count >= 5 then if d.c <= d.lo then low = low + 1 elseif d.c >= d.hi then high = high + 1 end end
    end
  end
  return { list = list, by = by, last = last, made = now, first = first, index = index, up = up, down = down, low = low, high = high, scan = h and num(h.t), shipped = ship }
end
local runner
local function finish(r)
  job, dirty = nil, false
  MK.list, MK.by, MK.now = r.list, r.by, r
  stamp = stamp + 1
  Q:Send("QC_MARKET")
end
MK.SLICE = 6                             -- milliseconds a frame
local function step()
  if not job then runner:Hide() return end
  MK.from = debugprofilestop and debugprofilestop() or 0
  local ok, r = coroutine.resume(job)
  -- (not again and again: tomorrow, or with the next scan)
  if not ok then job, dirty = nil, false; if MK.now then MK.now.made = today() end; runner:Hide(); if geterrorhandler then geterrorhandler()(r) end return end
  if coroutine.status(job) == "dead" then runner:Hide(); finish(r) end
end
local function pause() if coroutine.running() and debugprofilestop and debugprofilestop() - (MK.from or 0) > MK.SLICE then coroutine.yield() end end
-- everything is there (true), or it's being worked out: QC_MARKET says when
-- how many days old the prices are (it goes on past midnight)
function MK.Age() return MK.now and today() - MK.now.last or 0 end
function MK.Ready()
  -- (another day has begun: what was today's is yesterday's)
  if MK.now and not job and MK.now.made ~= today() then dirty = true end
  if not dirty then return true end
  if not (Q.db and D:Ready() and D.db) then return false end
  if _G.QUESTICUS_SYNC then finish(work(function() end)) return true end
  if not job then
    job = coroutine.create(function() return work(pause) end)
    if not runner then runner = Q.Worker(); runner:SetScript("OnUpdate", step) end
    runner:Show()
  end
  return MK.now ~= nil
end
function MK.Stale() dirty, job = true, nil end
function MK.Stamp() return stamp end
function MK.Busy() return job ~= nil end

-- ------------------------------------------------------------------ what usually happens next
-- the kinds: { word, colour name }
MK.KIND = { buy = { "Buy", "good" }, sell = { "Sell now", "gold" }, high = { "Good price to sell", "gold" }, flood = { "Leave it, too many on sale", "bad" }, fall = { "Still falling, wait", "bad" },
  steady = { "Steady, sell any day", "text" }, none = { "Nothing to do", "text" }, old = { "Seen some days ago", "text" } }
function MK.Odds(kind) return MD.odds[kind] or MD.odds.any end
-- after 1, 3, 5 days (k = 1, 2, 3): a quarter of such cases ended under the first price, half under the second, a quarter over the third
function MK.Likely(d, k)
  local key
  if d.kind == "buy" or d.kind == "sell" then key = d.kind .. d.calm
  else
    local b, x = 0, d.e and exp(d.e) or 1
    for _, e in ipairs(MD.edge) do if x > e then b = b + 1 end end
    key = "b" .. b .. d.calm
  end
  local r = MD.range[key]
  local i = (k - 1) * 3
  -- (cheap things sometimes stand there at ten times as much: nothing to draw, or to hope for)
  local top = max(d.u or d.c, d.c) * 1.3
  return min(top, d.c * r[i + 1]), min(top, d.c * r[i + 2]), min(top, d.c * r[i + 3])
end
function MK.Why(d)
  local o, any = MK.Odds(d.kind), MD.odds.any
  if d.kind == "old" then return L("This price is %d days old. Open the auction house for today's: then you see what to do.", d.age) end
  if not d.e then return L["Seen on too few days to know its usual price."] end
  if d.kind == "buy" then return L("Under its usual price and far under what it costs on other realms, and not because there are too many. %d of 100 such buys had made a profit after 3 days, against %d of 100 for any buy.", o.win, any.win)
  elseif d.kind == "sell" then return L("Dearer than usual here, and dearer than on other realms. In %d of 100 such cases it was cheaper 3 days later.", o.down)
  elseif d.kind == "high" then return L("Above its usual price. In %d of 100 such cases it was cheaper 3 days later.", o.down)
  elseif d.kind == "flood" then return L("Cheap because the auction house is full of them. Only %d of 100 such buys had made a profit after 3 days.", o.win)
  elseif d.kind == "fall" then
    if not d.o then return L("Under its usual price. What it costs on other realms isn't known, so it may just be falling: only %d of 100 such buys had made a profit after 3 days.", o.win) end
    return L("Under its usual price, but other realms aren't much dearer. Only %d of 100 such buys had made a profit after 3 days.", o.win)
  elseif d.kind == "steady" then return L["The price hardly moves. Good to make or farm and sell, but there's nothing to win by holding it."] end
  return L("Close to its usual price. Bought now and sold later, only %d of 100 made a profit: the auction house keeps 5%%.", o.win)
end
function MK.Steady(d) return d.calm == 0 and L["Steady"] or d.calm == 1 and L["Moves a bit"] or L["Wild"] end
-- buy under / it may be sold at / what's under it isn't worth it
function MK.BuyUnder(d)
  if not d.u then return nil end
  if d.kind == "buy" then return max(d.c, d.u * 0.85) end
  local p = d.u * 0.7
  return d.o and min(p, d.o * 0.7) or p
end
function MK.Moves(d) return d.v and floor(d.v * 67 + 0.5) or nil end          -- (percent on a normal day)

-- ------------------------------------------------------------------ new prices
local function fresh() if MK.Take() then MK.Ready() end end
Q:On("AUCTION_HOUSE_CLOSED", function() Q.After(1.5, fresh) end)
Q:On("QC_READY", function()
  local E = _G.EyeKneed
  -- (the collector reads the same list, a bit longer)
  if type(E) == "table" and E.On and E.Prices then pcall(E.On, E, "IN_PRICES", function() Q.Throttle("market", 6, fresh) end) end
end)
Q:On("QC_FACTION_CHANGED", function() MK.Stale(); MK.now = nil; MK.list, MK.by = {}, {} end)
