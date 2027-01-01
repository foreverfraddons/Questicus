-- The trading desk (user 2026-12-26: "Add A and B As seperate tabs ... The trade desk needs to intergrate everarrow, and the actual auction house to
-- automate and guide the process as much as possible"): what to do at the auction house and what became of it. A plan for each of the four ways -
-- sell now, buy low and sell later, buy out and relist, leave alone -, the list of what you want done there, the way there with EverArrow (the
-- nearest auction house of your side, the mailbox for what you bought, back to put it up), and your trades until they're sold.
-- Nothing is put on the list, bought or sold without a click of yours. The page: HubDesk.lua; the window at the auction house: AuctionHelp.lua.
local Q = Questicus
local L = Q.L
local D = Q.Data
local MK = Q.Market
local DK = {}
Q.Desk = DK
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
DK.DAYS = 5                              -- so long a trade waits for its price
DK.SHARE = 0.25                          -- of your trading gold at most in one good
local CUT = 1 - MK.CUT
local function clock() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end
local function name(id) return (Q.T.Kit.ItemLook(id)) end
DK.Name = name
local function text(v) return Q.MarketPage and Q.MarketPage.Money(v) or tostring(v) end

function DK.Cfg()
  local c = Q.char
  if not c then return { jobs = {}, trades = {} } end
  if type(c.desk) ~= "table" then c.desk = {} end
  local t = c.desk
  if type(t.jobs) ~= "table" then t.jobs = {} end
  if type(t.trades) ~= "table" then t.trades = {} end
  return t
end
local function changed() Q:Send("QC_DESK") end
function DK.Have(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, n = pcall(f or function() end, id)
  return ok and not Q.Secret(n) and tonumber(n) or 0
end
function DK.Purse()
  local ok, v = pcall(GetMoney or function() end)
  return ok and not Q.Secret(v) and tonumber(v) or 0
end
-- how much of your gold you trade with: a share of it
DK.SHARES = { 0.1, 0.25, 0.5 }
function DK.Share() local s = tonumber(DK.Cfg().share); return s and s > 0 and s <= 1 and s or 0.25 end
function DK.Budget() return floor(DK.Purse() * DK.Share()) end

-- ------------------------------------------------------------------ what's on sale, cheapest first
-- your last look at it in the auction house itself (ten minutes): { t, rows = { { price of one, number }, ... } }
DK.book = {}
function DK.Seen(id, rows) DK.book[id] = { t = clock(), rows = rows } end
function DK.Offers(id) local b = DK.book[id]; return b and clock() - b.t < 600 and b.rows or nil end
-- the same as a few steps, cheapest first: { lo, hi = its lowest and highest price, n, cost }, and whether they are the real offers. From the offers when
-- they were seen: a new step where the price jumps most. Else from the last scan: a quarter of them each, up to three (the lowest price, and the prices a
-- quarter, half and three quarters of them lie under)
DK.STEPS = 8
function DK.Ladder(d)
  local rows = DK.Offers(d.id)
  local out = {}
  if rows then
    if #rows == 0 then return out, true end
    -- (what somebody asks far too much for is no price)
    local far, l = rows[1][1] * 4, {}
    for i, r in ipairs(rows) do if r[1] <= far then l[i] = r else break end end
    local jump = {}
    for i = 2, #l do jump[#jump + 1] = { i, l[i][1] / max(1, l[i - 1][1]) } end
    table.sort(jump, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local cut = {}
    for i = 1, min(DK.STEPS - 1, #jump) do if jump[i][2] > 1 then cut[jump[i][1]] = true end end
    for i, r in ipairs(l) do
      if i == 1 or cut[i] then out[#out + 1] = { lo = r[1], hi = r[1], n = 0, cost = 0 } end
      local o = out[#out]
      o.hi, o.n, o.cost = r[1], o.n + r[2], o.cost + r[1] * r[2]
    end
    return out, true
  end
  if not d.z then return out, false end
  local n = floor((d.a or 0) / 4 + 0.5)
  for i = 1, 3 do
    local a, b = d.z[i], max(d.z[i], d.z[i + 1])
    out[i] = { lo = a, hi = b, n = n, cost = floor(n * (a + b) / 2 + 0.5) }
  end
  return out, false
end

-- ------------------------------------------------------------------ the plans
-- a few at a time: too many of yours at once and the price goes down under you
function DK.Batch(d, have)
  local n = max(5, ceil((d and d.a or 0) * 0.15))
  return have <= n * 1.5 and have or n
end
function DK.Selling(d)
  local have = DK.Have(d.id)
  return { way = "sell", d = d, have = have, n = have > 0 and DK.Batch(d, have) or 0, at = d.c, get = d.c * CUT }
end
function DK.Buying(d, budget)
  budget = budget or DK.Budget()
  local most = floor(budget * DK.SHARE / max(1, d.c))
  local n = min(most, ceil(d.a * 0.15))
  local under = MK.BuyUnder(d) or d.c
  return { way = "buy", d = d, n = n, cost = n * d.c, under = under, target = d.u, gain = (d.u * CUT - d.c) * n }
end
-- buy the k cheapest steps and put them up just under what is left (user 2026-12-30: "more clear, show potential profits, what they should be reslisted
-- for"). One plan for the list, the page and the trip. n 0: nothing to do here. win: all of them sell at your price; half: half of them do, the rest at the
-- usual price; fall: the price falls back before any sell; even: so many have to sell until you have your gold back
function DK.Buyout(d, k)
  local steps, live = DK.Ladder(d)
  local p = { way = "out", d = d, steps = steps, live = live, k = 0, n = 0, cost = 0, to = 0, at = 0, back = 0, win = 0, half = 0, fall = 0, even = 0 }
  if #steps < 2 then return p end
  k = max(1, min(#steps - 1, k or DK.BestStep(d, steps, live)))
  for i = 1, k do p.n, p.cost = p.n + steps[i].n, p.cost + steps[i].cost end
  p.k, p.to = k, steps[k].hi
  -- (the scan only knows between which prices the next ones lie: the middle)
  local nx = steps[k + 1]
  p.at = max(1, live and nx.lo - 1 or floor((nx.lo + nx.hi) / 2))
  local low = min(p.at, d.u or d.c)
  local h = floor(p.n / 2)
  p.low = low
  p.back = floor(p.n * p.at * CUT)
  p.win, p.half, p.fall = p.back - p.cost, floor((h * p.at + (p.n - h) * low) * CUT) - p.cost, floor(p.n * low * CUT) - p.cost
  p.even = p.n > 0 and ceil(p.cost / (p.at * CUT)) or 0
  return p
end
-- is there something in it, with your trading gold?
function DK.Pays(p) return p.n > 0 and p.win > 0 and p.even <= p.n * 0.8 end
-- at the auction house: is it still worth it with the offers there now? Everything the trip buys (and has bought) against what is left on sale then.
-- Returns yes or no, the price to put them up at, what the next one costs
-- (want: as many as your gold is good for now)
function DK.StillPays(job, rows, want)
  local n, cost, nx, low = 0, 0, nil, nil
  want = min(job.n, want or job.n)
  for _, r in ipairs(rows) do
    if r[2] > 0 then
      low = low or r[1]
      -- (what somebody asks far too much for is no price: as on the page)
      if r[1] > low * 4 then break end
      local k = r[1] <= job.most and min(want - n, r[2]) or 0
      n, cost = n + k, cost + k * r[1]
      if k < r[2] then nx = r[1] break end
    end
  end
  local e = DK.Trade(job.id)
  if e and e.out and e.sold == 0 and #e.up == 0 then n, cost = n + e.n, cost + e.paid end
  -- (a better price than planned, but no dream: half again at most)
  local agreed = tonumber(job.agreed) or tonumber(job.target) or job.most
  job.agreed = agreed
  local at = nx and max(1, min(nx - 1, floor(agreed * 1.5))) or agreed
  return DK.Pays({ n = n, win = floor(n * at * CUT) - cost, even = ceil(cost / (at * CUT)) }), at, nx
end
-- up to the biggest jump in price that pays and that you can pay for; not further: the more you ask, the less likely it holds. Nothing fits: the biggest
function DK.BestStep(d, steps, live)
  if not steps then steps, live = DK.Ladder(d) end
  local best, any, far, most = nil, 1, 0, 0
  for k = 1, #steps - 1 do
    -- (from the scan: what is put up lies between the quarters, so what it is over the last price bought)
    local a, b = steps[k], steps[k + 1]
    local j = (live and b.lo or (b.lo + b.hi) / 2) / max(1, live and a.hi or (a.lo + a.hi) / 2)
    if j > most then any, most = k, j end
    if j > far then
      local p = DK.Buyout(d, k)
      if DK.Pays(p) and p.cost <= DK.Budget() then best, far = k, j end
    end
  end
  return best or any
end
-- the goods of a way, the most worth doing first
function DK.List(way)
  local l = {}
  for _, d in ipairs(MK.list) do
    if way == "sell" and d.kind == "sell" then l[#l + 1] = { d = d, key = d.m, p = DK.Selling(d) }
    elseif way == "buy" and d.kind == "buy" then local p = DK.Buying(d); l[#l + 1] = { d = d, key = p.gain, p = p }
    elseif way == "out" and d.z and d.z[4] > d.z[2] * 1.12 and (d.kind == "none" or d.kind == "steady") then
      local p = DK.Buyout(d)
      if p.n >= 3 and DK.Pays(p) and p.win > p.cost * 0.05 then l[#l + 1] = { d = d, key = p.win, p = p } end
    elseif way == "leave" and (d.kind == "flood" or d.kind == "fall") then l[#l + 1] = { d = d, key = d.m, p = {} } end
  end
  table.sort(l, function(a, b)
    -- (what you have in your bags can be sold now)
    local x, y = (a.p.have or 0) > 0, (b.p.have or 0) > 0
    if x ~= y then return x end
    -- (what your trading gold doesn't do for comes last)
    if way == "out" then local e, f = a.p.cost <= DK.Budget(), b.p.cost <= DK.Budget(); if e ~= f then return e end end
    if a.key ~= b.key then return a.key > b.key end
    return a.d.id < b.d.id
  end)
  if way == "out" then for i = #l, 13, -1 do l[i] = nil end end
  return l
end

-- ------------------------------------------------------------------ the list of what you want done there
-- { way = "sell" / "buy" / "out", id, n, most (pay at most for one), target (sell it at later), t }
function DK.Jobs()
  local l = DK.Cfg().jobs
  for i = #l, 1, -1 do local j = l[i]; if type(j) ~= "table" or type(j.id) ~= "number" or type(j.n) ~= "number" or j.n < 1 or clock() - (tonumber(j.t) or 0) > 86400 then table.remove(l, i) end end
  return l
end
function DK.Job(id) for i, j in ipairs(DK.Jobs()) do if j.id == id then return j, i end end end
function DK.Add(p)
  local d = p.d
  if (p.n or 0) < 1 then return nil end
  local j = { way = p.way, id = d.id, n = p.n, t = clock() }
  if p.way == "buy" then j.most, j.target = floor(p.under), floor(p.target)
  elseif p.way == "out" then j.most, j.target = p.to, p.at end
  local _, i = DK.Job(d.id)
  local l = DK.Cfg().jobs
  if i then l[i] = j else l[#l + 1] = j end
  changed()
  return j
end
-- (job: only if it is still this one, not another put on for the same good since)
function DK.Drop(id, job)
  local j, i = DK.Job(id)
  if i and (not job or j == job) then table.remove(DK.Cfg().jobs, i); changed() end
  if #DK.Jobs() == 0 and DK.leg then DK.Stop() end
end

-- ------------------------------------------------------------------ your trades
-- { id, n = bought, paid, t, target, days, out, left = not on sale and not sold, up = { { n, price, t, hours }, ... }, past = the same, taken for
-- come back (a sale mail read late says otherwise), sold, got, own = yours from the start, done }
local function trades()
  local l = DK.Cfg().trades
  for i = #l, 1, -1 do
    local e = l[i]
    if type(e) ~= "table" or type(e.id) ~= "number" or type(e.n) ~= "number" or type(e.t) ~= "number" then table.remove(l, i)
    else
      e.up = type(e.up) == "table" and e.up or {}
      if type(e.past) ~= "table" then e.past = nil end
      e.left, e.sold, e.got, e.paid = tonumber(e.left) or 0, tonumber(e.sold) or 0, tonumber(e.got) or 0, tonumber(e.paid) or 0
      if e.done and clock() - e.done > 3 * 86400 or clock() - e.t > 45 * 86400 then table.remove(l, i) end
    end
  end
  return l
end
DK.Trades = trades
function DK.Trade(id) for i = #trades(), 1, -1 do local e = trades()[i]; if e.id == id and not e.done then return e end end end
function DK.Bought(id, n, paid, job)
  if n < 1 then return end
  local e = DK.Trade(id)
  if e and not e.own and #e.up == 0 and e.sold == 0 and clock() - e.t < 86400 and (e.out or false) == (job.way == "out") then
    e.n, e.left, e.paid, e.target = e.n + n, e.left + n, e.paid + paid, max(e.target or 0, job.target or 0)
  else
    e = { id = id, n = n, left = n, paid = paid, t = clock(), target = job.target, days = job.way == "out" and 1 or DK.DAYS, out = job.way == "out" or nil, up = {}, sold = 0, got = 0 }
    table.insert(DK.Cfg().trades, e)
  end
  DK.fresh = (DK.fresh or 0) + n
  changed()
  -- (the answer came after you had closed the auction house)
  if not DK.there then DK.fresh = 0; if DK.Auto() then Q.After(0.5, function() DK.ToMail(true) end) end end
end
-- put up: for a trade (its part of them; what was more comes from your own goods), or goods of your own
local function own(id)
  for _, e in ipairs(trades()) do if e.id == id and e.own and not e.done then return e end end
  local e = { id = id, n = 0, left = 0, paid = 0, t = clock(), own = true, up = {}, sold = 0, got = 0 }
  table.insert(DK.Cfg().trades, e)
  return e
end
function DK.Posted(id, n, price, hours, trade)
  local nm = Q.GetItemInfo(id)
  local function up(e, k)
    e.up[#e.up + 1] = { k, price, clock(), hours or 24 }
    -- (as the game calls it: the mail names it so, and after a login it may not know the name yet)
    if type(nm) == "string" and not Q.Secret(nm) then e.nm = nm end
  end
  local k = 0
  if trade and not trade.done then
    k = min(n, trade.left)
    if k > 0 then trade.left, trade.past = trade.left - k, nil; up(trade, k) end
  end
  if n > k then local e = own(id); e.n = e.n + n - k; up(e, n - k) end
  changed()
end
-- an auction of yours was sold: the money came with the mail (Ledger.lua). count, deposit: from its invoice, when it says so
function DK.Sold(what, copper, count, deposit)
  if type(what) ~= "string" or not copper or copper <= 0 then return end
  local net = max(1, copper - (tonumber(deposit) or 0))
  count = tonumber(count)
  if count and count <= 0 then count = nil end
  -- every lot of yours of this good; past: taken for come back, unless nothing on sale fits
  local lots = {}
  for _, e in ipairs(trades()) do
    if (e.nm or name(e.id)) == what then
      if not e.done then for _, u in ipairs(e.up) do lots[#lots + 1] = { e = e, u = u } end end
      for _, u in ipairs(e.past or {}) do lots[#lots + 1] = { e = e, u = u, past = true } end
    end
  end
  -- (put up in one go it's one auction, though a part of it may be a trade's and the rest your own: same price, same moment)
  local function same(a, b) return a.past == b.past and a.e.id == b.e.id and a.u[2] == b.u[2] and math.abs(a.u[3] - b.u[3]) < 2 end
  local best
  for _, x in ipairs(lots) do
    local sum = 0
    for _, o in ipairs(lots) do if same(x, o) then sum = sum + o.u[1] end end
    local k = min(sum, count or max(1, floor(net / (x.u[2] * CUT) + 0.5)))
    -- (the one this money fits best, the oldest of the same)
    local off = math.abs(net / ((count or k) * x.u[2] * CUT) - 1) + (x.past and 0.02 or 0)
    if not best or off < best.off - 0.01 then best = { x = x, k = k, off = off } end
  end
  -- (the money fits none of them: something else of that name, sold by hand)
  if not best or best.off > 0.3 then return end
  local rest, first = best.k, nil
  for _, o in ipairs(lots) do
    if rest > 0 and same(best.x, o) then
      local e, u = o.e, o.u
      local k = min(rest, u[1])
      rest = rest - k
      u[1] = u[1] - k
      if o.past then if e.own then e.n = e.n + k else e.left = max(0, e.left - k) end end
      local l = o.past and e.past or e.up
      if u[1] <= 0 then for i = #l, 1, -1 do if l[i] == u then table.remove(l, i) end end end
      e.sold, e.got = min(e.n, e.sold + k), e.got + floor(copper * k / best.k + 0.5)
      if e.sold >= e.n or e.left <= 0 and #e.up == 0 then e.done = e.done or clock() end
      first = first or e
    end
  end
  changed()
  return first
end
function DK.Forget(i) local l = trades(); if l[i] then table.remove(l, i); changed() end end
-- how it stands: { key, words, colour, now = the price today, gain = made so far, with what is left at today's price, ready = put it up now }
function DK.State(e)
  local d = MK.by[e.id]
  local now = d and d.c or nil
  local have = DK.Have(e.id)
  -- its time at the auction house is over: sold (the money is in the mail), or back (they are, too). Only seen in your bags again they weren't sold
  local up, over = 0, 0
  for i = #e.up, 1, -1 do
    local u = e.up[i]
    if clock() - (tonumber(u[3]) or 0) > (tonumber(u[4]) or 24) * 3600 + 1800 then
      if have >= u[1] + (e.own and 0 or e.left) then
        if e.own then e.n = max(e.sold, e.n - u[1]) else e.left = e.left + u[1] end
        -- (you may hold others of it: then this was only a guess, and the mail has the last word)
        e.past = e.past or {}
        table.insert(e.past, u)
        table.remove(e.up, i)
      else over = over + u[1] end
    else up = up + u[1] end
  end
  local rest = up + over + (e.own and 0 or e.left)
  local s = { now = now, up = up, have = have, gain = e.got + (now and rest * now * CUT or 0) - e.paid }
  if e.own and #e.up == 0 and not e.done then e.done = clock() end
  if e.done then
    s.key, s.gain = "done", e.got - e.paid
    if e.got > 0 then s.words, s.color = L("Sold for %s", text(e.got)), "good" else s.words, s.color = L["Not sold"], "dim" end
    return s
  end
  local day = floor((clock() - e.t) / 86400) + 1
  if e.left <= 0 or e.own then
    if up > 0 then s.key, s.words, s.color = "up", L("%d on sale at %s", up, text(e.up[1] and e.up[1][2] or 0)), "text"
    else s.key, s.words, s.color = "over", L["Time is up: look in your mailbox"], "gold" end
    return s
  end
  if have <= 0 then
    if (e.mailed or 0) == 0 then s.key, s.words, s.color = "mail", L["In your mailbox"], "gold"
    else s.key, s.words, s.color = "gone", L["Not in your bags any more"], "dim" end
    return s
  end
  if e.mailed ~= 1 then e.mailed = 1 end
  -- (a price of some days ago says nothing about today)
  local fresh = MK.now and MK.Age() <= 1
  if e.out then s.key, s.words, s.color, s.ready = "ready", L("Put it up at %s", text(e.target)), "gold", true
  elseif now and fresh and e.target and now >= e.target * 0.97 then s.key, s.words, s.color, s.ready = "ready", L["Its price is there: sell now"], "good", true
  elseif day > e.days then s.key, s.words, s.color, s.ready = "late", L("Day %d: sell it and move on", day), "bad", true
  else s.key, s.words, s.color = "wait", L("Day %d of %d: wait", day, e.days), "dim" end
  return s
end

-- what there is to do at the auction house now, in this order: put up what's ready, sell what you asked for, buy. auto = without being asked for
-- (asked: you pressed a button, so the switch "Guide me" doesn't matter)
function DK.Queue(asked)
  local out, seen = {}, {}
  if DK.Cfg().off and not asked then return out end
  for _, e in ipairs(trades()) do
    if not e.done and not seen[e.id] then
      local s = DK.State(e)
      if s.ready and s.have > 0 then seen[e.id] = true; out[#out + 1] = { way = "sell", id = e.id, n = min(e.left, s.have), trade = e, auto = true } end
    end
  end
  for _, j in ipairs(DK.Jobs()) do if j.way == "sell" and not seen[j.id] and DK.Have(j.id) > 0 then seen[j.id] = true; out[#out + 1] = { way = "sell", id = j.id, n = min(j.n, DK.Have(j.id)), job = j } end end
  for _, x in ipairs(DK.List("sell")) do
    if x.p.have > 0 and not seen[x.d.id] then seen[x.d.id] = true; out[#out + 1] = { way = "sell", id = x.d.id, n = x.p.n, auto = true } end
  end
  for _, j in ipairs(DK.Jobs()) do if j.way ~= "sell" and not seen[j.id] then seen[j.id] = true; out[#out + 1] = { way = j.way, id = j.id, n = j.n, most = j.most, target = j.target, job = j } end end
  return out
end
function DK.Auto() return not DK.Cfg().off end
function DK.SetAuto(on) DK.Cfg().off = not on or nil; changed() end

-- ------------------------------------------------------------------ the way there, with EverArrow
local SOURCE = "Questicus trade"
DK.leg = nil                             -- "ah" / "mail": where the arrow leads
local function ea() return Q.Arrow and Q.Arrow.EverArrow and Q.Arrow.EverArrow() end
-- the auctioneers of your own side (the goblins' house is another market), as "c123"
local ours, oursFor
local function auctioneers()
  local side = Q.player and Q.player.faction
  if ours and oursFor == side and #ours > 0 then return ours end
  ours, oursFor = {}, side
  for id, s in pairs(D.db and type(D.db.nsvc) == "table" and D.db.nsvc or {}) do
    if type(s) == "string" and s:find("a", 1, true) and D:Faction(id) == side then ours[#ours + 1] = "c" .. id end
  end
  table.sort(ours)
  return ours
end
DK.Auctioneers = auctioneers
-- { key, p, name, zone, secs } the auction house you get to first; kept for half a minute
local near
function DK.Nearest()
  local t = GetTime and GetTime() or 0
  if near and t - near.t < 30 and t >= near.t then return near.key and near or nil end
  near = { t = t }
  if not (D:Ready() and D.db) then return nil end
  local ok, p, k, secs = pcall(Q.Planner.NearestOf, auctioneers(), D.Open)
  if ok and p and k then
    local m = D:MapPos(p)
    near.key, near.p, near.secs, near.name = k, p, secs, D:Name(k)
    near.zone = m and Q.Hub and Q.Hub.MapName and Q.Hub.MapName(m) or nil
  end
  return near.key and near or nil
end
local function lead(p, title, key, leg, auto)
  local e = ea()
  if not e then Q:Print(L["EverArrow isn't loaded - Questicus needs it for the arrow (it comes with Questicus)."]) return false end
  local m, x, y = D:MapPos(p)
  if not m then return false end
  local okT, tg = pcall(e.Targets or function() end, e)
  local old = okT and type(tg) == "table" and tg[SOURCE]
  -- (one that was reached or stopped is finished for EverArrow: asked for again, it has to go first)
  if type(old) == "table" and old.done then pcall(e.ClearTarget, e, SOURCE) end
  local ok, done = Q.Arrow.Trip(e, { source = SOURCE, map = m, x = x, y = y, title = title, key = key, what = key and "talk" or nil }, auto)
  if not (ok and done) then Q:Print(L["Can't put a waypoint there."]) return false end
  DK.leg = leg
  changed()
  return true
end
function DK.Stop()
  local was = DK.leg
  DK.leg = nil
  local e = ea()
  -- (also one you stopped and took up again in EverArrow itself)
  local ok, tg = pcall(e and e.Targets or function() end, e)
  if e and (was or ok and type(tg) == "table" and tg[SOURCE]) then pcall(e.ClearTarget, e, SOURCE) end
  if was then changed() end
end
-- to the auction house; standing in front of it, the window there takes over
function DK.Go(auto)
  if Q.AuctionHelp and Q.AuctionHelp.Open() then Q.AuctionHelp.Start(true) return true end
  local n = DK.Nearest()
  if not n then Q:Print(L["No auction house of your side is known."]) return false end
  local ok = lead(n.p, L("Auction house: %s", n.name or ""), n.key, "ah", auto)
  if ok then Q:Print(L("EverArrow leads you to the auction house: %s.", (n.name or "") .. (n.zone and ", " .. n.zone or ""))) end
  return ok
end
-- the nearest mailbox on your side's or nobody's ground
function DK.Mailbox()
  local here = D:PlayerPos()
  local list = D.db and D.db.spf and D.db.spf.Mailboxes
  if not here or type(list) ~= "table" then return nil end
  local side = Q.player and Q.player.faction
  local foe = side == "H" and "a" or side == "A" and "h" or "?"
  local best, bd
  for _, r in pairs(list) do
    if type(r) == "table" and r.map == here.i and tonumber(r.x) and tonumber(r.y) and (D.db.mside and D.db.mside[r.id] or "") ~= foe then
      local d = (r.x - here.x) ^ 2 + (r.y - here.y) ^ 2
      if not bd or d < bd then best, bd = r, d end
    end
  end
  -- (some 400 yards: one of this town, not of the next zone)
  if best and bd < 400 * 400 then return { i = best.map, x = best.x, y = best.y }, math.sqrt(bd) end
end
-- auto: by itself. While EyeKneed leads you somewhere the arrow stays with that
function DK.ToMail(auto)
  DK.mailSoon = clock()
  local p = not (auto and Q.Arrow.EyeFirst(SOURCE)) and DK.Mailbox()
  if not p then Q:Print(L["What you bought is in your mailbox."]) return false end
  local ok = lead(p, L["Mailbox: what you bought"], nil, "mail", auto)
  if ok then Q:Print(L["What you bought is in your mailbox - EverArrow leads you there."]) end
  return ok
end
-- bought something this visit: to the mailbox; bought to put up again: back to the auctioneer once it's in your bags
-- (EverArrow is done with its way a few steps before you open the mailbox: that you were sent there is remembered here)
-- (on the way to the mailbox, and the auction house opened once more: the way goes on after it)
Q:On("AUCTION_HOUSE_SHOW", function() DK.there = true; DK.fresh = 0; DK.again = DK.leg == "mail"; DK.Stop() end)
Q:On("AUCTION_HOUSE_CLOSED", function()
  if not DK.there then return end
  DK.there = nil
  if ((DK.fresh or 0) > 0 or DK.again) and DK.Auto() then DK.fresh, DK.again = 0, nil; Q.After(0.5, function() DK.ToMail(true) end) end
end)
Q:On("MAIL_SHOW", function()
  if DK.leg == "mail" then DK.Stop() end
  if DK.mailSoon and clock() - DK.mailSoon < 3600 then DK.atMail = true end
  DK.mailSoon = nil
end)
Q:On("MAIL_CLOSED", function()
  if not DK.atMail then return end
  DK.atMail = nil
  Q.After(1, function()
    if DK.leg or not DK.Auto() or Q.Arrow.EyeFirst(SOURCE) then return end
    for _, e in ipairs(trades()) do if e.out and not e.done and e.left > 0 and DK.Have(e.id) > 0 then DK.Go(true) return end end
  end)
end)
-- (EverArrow says it's over: reached, or stopped by you)
local hooked
Q:On("QC_READY", function()
  local e = ea()
  if hooked or not (e and type(rawget(e, "RegisterCallback")) == "function") then return end
  hooked = true
  for _, ev in ipairs({ "ARRIVED", "STOPPED" }) do pcall(e.RegisterCallback, e, ev, function(t) if type(t) == "table" and t.source == SOURCE and DK.leg then DK.leg = nil; changed() end end) end
end)
Q:On("QC_AH_SOLD", DK.Sold)

-- after a scan: what may be sold now, said once a day
Q:On("QC_MARKET", function()
  if not (Q.char and MK.now and MK.now.scan and clock() - MK.now.scan < 86400) then return end
  local d = MK.Today()
  for _, e in ipairs(trades()) do
    if not e.done and e.told ~= d then
      local s = DK.State(e)
      if s.key == "ready" and not e.out then e.told = d; Q:Print(L("%s is at %s: time to sell the %d you bought.", name(e.id), text(s.now), e.left)) end
    end
  end
end)
