-- Economics > Trading desk (design board MarketDesk): what to do with your gold today. Four ways - sell now, buy low and sell later, buy out and put it
-- up dearer, leave alone -, the goods of each, a plan for the one you picked with what the chances really were, your trip to the auction house and
-- your trades. What is behind it: Desk.lua; the numbers: Market.lua; what happens at the auction house: AuctionHelp.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local K = T.Kit
local MK, DK, HM = Q.Market, Q.Desk, Q.MarketPage
local MD = Q.MarketData
local floor, max, min, exp = math.floor, math.max, math.min, math.exp
local GREEN, RED, ORANGE = { 0.5, 0.83, 0.54 }, { 1, 0.54, 0.44 }, { 0.88, 0.66, 0.5 }
local DP = {}
Q.DeskPage = DP
local m = HM.Money
local WAYS = { { "sell", "Sell now", "gold" }, { "buy", "Buy low, sell later", GREEN }, { "out", "Buy out and relist", ORANGE }, { "leave", "Leave alone", RED } }
local SHORT = { sell = "Sell", buy = "Buy", out = "Buy out" }

-- from the exchange: this good, on this page
function DP.Open(d)
  local st = HB.St("eco")
  st.tab, st.dway, st.did, st.doff = "desk", (d.kind == "sell" or d.kind == "buy") and d.kind or "leave", d.id, 0
  HB.canvasTop(); HB.Refresh()
end
local function minutes(s) return s and (s < 90 and L["1 min"] or L("%d min", floor(s / 60 + 0.5))) or nil end

-- the plan in words: head, three numbers, steps, chances
local function plan(way, d, st)
  local p, o = nil, nil
  local P = { steps = {} }
  local function step(s) if s then P.steps[#P.steps + 1] = s end end
  if way == "sell" then
    p, o = DK.Selling(d), MD.odds.sell
    P.head = L("Sells for %s, usual price %s", m(d.c), m(d.u))
    P.nums = { { L["Put it up at"], m(d.c) }, { L["You get"], m(p.get), GREEN }, { L["In your bags"], tostring(p.have) } }
    P.odds, P.good, P.risk = o.down, true, L("%d of 100: so often it was cheaper 3 days later (%d cases like this on all realms).", o.down, o.n)
    if p.have > 0 then
      step(L["EverArrow leads you to the auction house."])
      step(L("The window there looks up today's price and puts up %d of your %d with one click.", p.n, p.have))
      step(L["Only for 12 hours: the price drops fast."])
      P.word = L("Sell %d", p.n)
    else
      step(L["You have none in your bags."])
      step(L("Farming or making it pays while it stays over %s.", m(d.u * 1.2)))
      step(L["Don't buy it now: it's far too dear."])
    end
  elseif way == "buy" then
    p, o = DK.Buying(d), MD.odds.buy
    P.head = L("%s here, %s on other realms", m(d.c), d.o and m(d.o) or "?")
    P.nums = { { L["Buy"], p.n > 0 and L("%d for %s", p.n, m(p.cost)) or "-" }, { L["Sell at"], m(p.target) }, { L["If it works"], p.n > 0 and "+" .. m(p.gain) or "-", GREEN } }
    P.odds, P.good = o.win, true
    P.risk = L("%d of 100: so often such a buy had made a profit after 3 days, against %d of 100 for any buy. The middle half ended between %d%% and %+d%%, so split your gold over several goods.", o.win, MD.odds.any.win, o.lo, o.hi)
    if p.n > 0 then
      step(L["EverArrow leads you to the auction house."])
      step(L("The window there buys up to %d, none over %s. Nothing without your click.", p.n, m(p.under)))
      step(L["Then the arrow leads you to the mailbox, where they arrive."])
      step(L("Questicus tells you when they're worth %s. Not there after %d days: sell and move on.", m(p.target), DK.DAYS))
      P.word = L("Buy %d", p.n)
    else step(L("One costs %s: more than a quarter of your trading gold. Too much for one bet.", m(d.c))) end
  elseif way == "out" then
    o = MD.odds.jump
    -- (a price you clicked counts for the offers it was clicked on, not for the ones read since)
    p = DK.Buyout(d, st.dstep and st.dseen == DK.Offers(d.id) and st.dstep or nil)
    P.head = L("%s on sale, usually %s each", BreakUpLargeNumbers and BreakUpLargeNumbers(d.a) or d.a, m(d.u or d.c))
    P.odds, P.risk = o.three, L("%d of 100: only so many jumps in price still held half of it after 3 days, on the first day %d of 100. Sell fast, or don't start.", o.three, o.one)
    P.out = p
    local dear = p.cost > DK.Budget()
    if p.n < 1 then step(L["There is no step up in price here: nothing to buy out."])
    elseif dear then P.stop = L["This costs more than your trading gold: click a lower price."]
    elseif p.win <= 0 then P.stop = L["There is no profit in it: click another price, or leave it."] end
    if p.n > 0 then
      step(L("The window at the auction house buys everything up to %s.", m(p.to)))
      step(L["The arrow leads you to the mailbox and back, then they go up at your price, a few at a time."])
      step(L["Cheaper ones come in? Buy them only if they are few. Many: sell what you have and stop."])
      if not p.live then P.note = L["Worked out from the last scan: the window there reads the real offers."] end
      if not P.stop then P.word = L("Buy out %d", p.n) end
    end
  else
    o = MD.odds[d.kind] or MD.odds.any
    P.head = L[MK.KIND[d.kind][1]]
    P.nums = { { L["Price now"], m(d.c) }, { L["Usual price"], d.u and m(d.u) or "-" }, { L["Buy under"], m(MK.BuyUnder(d)), GREEN } }
    P.odds, P.risk = o.win, L("%d of 100: only so many of these buys had made a profit after 3 days. Cheap alone isn't enough.", o.win)
    step(d.kind == "flood" and L["It looks cheap, but the auction house is full of them."] or L["It looks cheap, but it's just falling: other realms aren't much dearer."])
    step(L["You have some? Sell them only if you don't need them yourself."])
  end
  P.p = p
  return P
end

-- a gain or a loss
local function signed(v) return (v < 0 and "-" or "+") .. m(math.abs(v)) end
-- the plan of a buyout: what is on sale from the cheapest up with yours in between, what it costs and brings, and what can happen; returns the y under it
local LINE = 21
local function buyout(c, x, y, pw, P, st)
  local p = P.out
  if p.n < 1 then return y end
  local _, h = c:Text(x + 14, y, pw - 28, L["What's on sale. Click a price to buy up to it."], 12, "dim", { wrap = true })
  y = y + h + 5
  local most = p.n
  for _, s in ipairs(p.steps) do most = max(most, s.n) end
  local bx, bw = x + 84, pw - 84 - 92
  local function line(price, n, color, words, on, fn, tip)
    c:Card(x + 8, y, pw - 16, LINE - 1, { flat = true, fn = fn, tip = tip })
    c:Text(bx - 8, y + 4, 70, price, 12, on and "text" or "dim", { right = true })
    c:Round(bx, y + 4, max(4, floor(bw * n / most)), LINE - 9, color, on and 1 or 0.6)
    c:Text(bx + max(4, floor(bw * n / most)) + 7, y + 4, x + pw - 12 - bx - floor(bw * n / most) - 7, words, 12, on and "text" or "dim")
    y = y + LINE
  end
  for i, s in ipairs(p.steps) do
    if i == p.k + 1 then line((p.live and "" or "~") .. m(p.at), p.n, GREEN, L("yours: %d", p.n), true, nil, { L["Your price"], L["Just under what is left when you have bought the cheaper ones."] }) end
    local mine = i <= p.k
    line((p.live and "" or "~") .. m((mine or not p.live) and s.hi or s.lo), s.n, mine and ORANGE or "dim", mine and L("%d, you buy", s.n) or tostring(s.n), mine, i < #p.steps and function() st.dstep, st.dseen = i, DK.Offers(p.d.id); HB.Refresh() end or nil,
      { s.lo < s.hi and L("%d from %s to %s", s.n, m(s.lo), m(s.hi)) or L("%d for %s each", s.n, m(s.lo)), i < #p.steps and L["Click: buy up to here"] or false })
  end
  y = y + 5
  c:Rect(x + 13, y, pw - 26, 1, "line")
  local q = floor((pw - 26) / 2)
  local dear = p.cost > DK.Budget()
  for i, e in ipairs({ { L["You pay"], m(p.cost), L("for %d", p.n), dear and RED or "text" }, { L["Put up at"], (p.live and "" or "~") .. m(p.at), L["each"], "gold" },
    { L["You get"], m(p.back), L["after the 5% fee"], "text" }, { L["Profit"], signed(p.win), p.cost > 0 and HM.Move(p.win / p.cost) or "", p.win < 0 and RED or GREEN } }) do
    local ex, ey = x + 13 + ((i - 1) % 2) * q, y + 8 + (i > 2 and 40 or 0)
    c:Text(ex, ey, q - 6, e[1] .. ", " .. e[3], 12, "dim"); c:Text(ex, ey + 15, q - 6, e[2], 15, e[4])
  end
  y = y + 90
  c:Rect(x + 13, y, pw - 26, 1, "line")
  c:Text(x + 13, y + 8, pw - 26, L["What can happen"], 13, "accent")
  y = y + 27
  for _, e in ipairs({ { L["All of them sell at your price"], p.win }, { L["Half do, the rest at the usual price"], p.half }, { L["The price falls back before any sell"], p.fall } }) do
    local _, eh = c:Text(x + 13, y, pw - 26 - 76, e[1], 12, "text", { wrap = true })
    c:Text(x + pw - 13, y, 74, signed(e[2]), 12, e[2] < 0 and RED or GREEN, { right = true })
    y = y + max(15, eh) + 4
  end
  _, h = c:Text(x + 13, y + 3, pw - 26, p.even > p.n and L["Even if all of them sell, you lose gold."] or L("You have your gold back after %d of %d are sold at your price.", p.even, p.n), 12, p.even > p.n * 0.8 and RED or "text", { wrap = true })
  y = y + h + 8
  _, h = c:Text(x + 13, y, pw - 26, L["The deposit comes on top: you get it back for what sells."], 12, "dim", { wrap = true })
  y = y + h + 9
  if P.stop then _, h = c:Text(x + 13, y, pw - 26, P.stop, 12, RED, { wrap = true }); y = y + h + 9 end
  return y
end

local ROW = 40
function DP.Draw(c, w, y, st)
  MK.Ready()
  local none = HM.Empty(c, w, y)
  if none then return none end
  y = HM.Old(c, w, y)
  local now = MK.now
  local function set(f) return function() f(); HB.Refresh() end end
  -- your gold for it
  c:Card(0, y, w, 40, { under = true })
  local ix = now.index
  local r = #ix > 1 and ix[#ix][2] - 1 or 0
  local bx = w - 8
  for i = #DK.SHARES, 1, -1 do
    local s = DK.SHARES[i]
    bx = bx - c:Button(bx, y + 8, 0, 24, m(DK.Purse() * s), set(function() DK.Cfg().share = s end), { sel = DK.Share() == s, right = true, tip = L("%d%% of your gold", s * 100) }) - 4
  end
  c:Text(bx - 6, y + 14, 150, L["Gold to trade with"], 12, "dim", { right = true })
  c:Text(13, y + (math.abs(r) > 0.05 and 6 or 14), bx - 170, r < -0.05 and L("The 60 biggest goods lost %d%% since %s: sell what you farm the same day.", floor(-r * 100 + 0.5), HM.Day(ix[1][1])) or r > 0.05 and L("The 60 biggest goods rose %d%% since %s: no need to hurry with selling.", floor(r * 100 + 0.5), HM.Day(ix[1][1])) or L["What to do with your gold today."], 12, "text", { wrap = true, lines = 2 })
  y = y + 48
  -- the four ways
  local way = st.dway or "sell"
  local lists = {}
  for _, e in ipairs(WAYS) do lists[e[1]] = DK.List(e[1]) end
  local bw = floor((w - 18) / 4)
  local o = MD.odds
  local sub = { sell = { L("%d goods far over their price", #lists.sell), L("%d of 100 fell within 3 days", o.sell.down) }, buy = { L("%d goods worth buying", #lists.buy), L("%d of 100 paid off", o.buy.win) },
    out = { L["Set the price yourself"], L["High risk, needs much gold"] }, leave = { L("%d goods only look cheap", #lists.leave), L["Falling, or too many"] } }
  for i, e in ipairs(WAYS) do
    local x = (i - 1) * (bw + 6)
    c:Card(x, y, bw, 62, { sel = way == e[1], fn = set(function() st.dway, st.did, st.doff, st.dstep = e[1], nil, 0, nil end) })
    c:Text(x + 11, y + 9, bw - 18, L[e[2]], 13, e[3]); c:Text(x + 11, y + 27, bw - 18, sub[e[1]][1], 12, "text"); c:Text(x + 11, y + 43, bw - 18, sub[e[1]][2], 12, "dim")
  end
  y = y + 72
  local pw = 300
  local lw = w - pw - 12
  local list = lists[way]
  local cur
  for _, e in ipairs(list) do if e.d.id == st.did then cur = e end end
  cur = cur or list[1]
  -- the goods
  local ly = y
  local fit = 7
  local top = max(0, min(#list - fit, st.doff or 0))
  local function off(v) st.doff = max(0, min(#list - fit, v)); HB.Refresh() end
  if #list == 0 then
    local _, h = c:Text(4, ly + 4, lw - 8, way == "buy" and L["Nothing is worth buying today. That's normal: gold you keep is gold, too."] .. (MD.day0 + MD.days - 1 < MK.Today() - 6 and " " .. L["The other realms' prices are too old: they come with every update of Questicus."] or "")
      or way == "sell" and L["Nothing is far over its usual price today."] or way == "out" and L["Nothing fits today: it takes a good with few cheap offers and a big step to the next price. Needs a scan of your own auction house."] or L["Nothing here right now."], 12, "dim", { wrap = true })
    ly = ly + h + 14
  end
  local rw = #list > fit and lw - 12 or lw
  for i = 1, min(fit, #list - top) do
    local e = list[top + i]
    local d = e.d
    local ry = ly + (i - 1) * (ROW + 3)
    local nm, icon, ql, there = K.ItemLook(d.id)
    if not there then HB.loading = true end
    c:Card(0, ry, rw, ROW, { sel = cur == e, item = d.id, fn = set(function() st.did, st.dstep = d.id, nil end) })
    c:Icon(8, ry + 8, 24, icon, ql)
    local job = DK.Job(d.id)
    local have = way == "sell" and e.p.have or 0
    c:Text(40, ry + 7, rw - 40 - (way == "out" and 274 or 256), nm, 12, ql)
    c:Text(40, ry + 22, rw - 40 - 256, job and L["On your trip"] or have > 0 and L("You have %d", have) or way == "out" and (e.p.cost > DK.Budget() and L["More than your trading gold"] or L("%d of %d on sale", e.p.n, d.a)) or MK.Steady(d), 12, (job or have > 0) and "gold" or way == "out" and e.p.cost > DK.Budget() and RED or "dim")
    local a, b, g
    if way == "out" then
      local p = e.p
      local dear = p.cost > DK.Budget()
      for k, v in ipairs({ { L["You pay"], m(p.cost), dear and RED or "text" }, { L["Put up at"], (p.live and "" or "~") .. m(p.at), "gold" }, { L["If all sell"], signed(p.win), GREEN }, { L["If it falls"], signed(p.fall), p.fall < 0 and RED or GREEN } }) do
        local x = rw - 10 - (4 - k) * 66
        c:Text(x, ry + 7, 64, v[1], 12, "dim", { right = true }); c:Text(x, ry + 22, 64, v[2], 12, v[3], { right = true })
      end
    else HM.Spark(c, rw - 246, ry + 9, 40, 22, d, "dim") end
    if way == "out" then -- (above)
    elseif way == "sell" then local _, md = MK.Likely(d, 2); a, b, g = { L["Now"], m(d.c) }, { L["Usual"], m(d.u) }, { L["In 3 days"], HM.Move(md / d.c - 1), RED }
    elseif way == "buy" then a, b, g = { L["Now"], m(d.c) }, { L["Usual"], m(d.u) }, { L["If it works"], e.p.n > 0 and "+" .. m(e.p.gain) or "-", GREEN }
    else a, b, g = { L["Now"], m(d.c) }, { L["Usual"], m(d.u) }, { L["On sale"], (d.x or 0) > 0.1 and HM.Move(exp(d.x) - 1) or L["As usual"], (d.x or 0) > MD.rule.flood and RED or "text" } end
    for k, v in ipairs(way == "out" and {} or { a, b, g }) do local x = rw - 10 - (3 - k) * 66; c:Text(x, ry + 7, 64, v[1], 12, "dim", { right = true }); c:Text(x, ry + 22, 64, v[2], 12, v[3] or "text", { right = true }) end
  end
  if #list > fit then c:Slide(lw - 4, ly, fit * (ROW + 3) - 3, #list, fit, top, off); c:Wheel(0, ly, lw, fit * (ROW + 3), function(v) off(top - v * 2) end) end
  ly = ly + min(fit, #list) * (ROW + 3) + 7
  -- the trip
  local jobs = DK.Jobs()
  local near = DK.Nearest()
  local H = 62 + #jobs * 24 + (#jobs == 0 and 18 or 0)
  c:Card(0, ly, lw, H, { under = true, line = DK.leg and "accent" or nil })
  c:Text(13, ly + 11, lw * 0.4, L["Your trip"], 14, "accent")
  c:Text(lw - 13, ly + 12, lw * 0.56, near and (near.name or "") .. (near.zone and ", " .. near.zone or "") .. (near.secs and ", " .. minutes(near.secs) or "") or L["No auction house of your side is known."], 12, "dim", { right = true })
  local ty = ly + 34
  if #jobs == 0 then c:Text(13, ty, lw - 26, L["Nothing on it yet: pick a good and press its button."], 12, "dim"); ty = ty + 18 end
  for _, j in ipairs(jobs) do
    local nm, icon, ql = K.ItemLook(j.id)
    c:Icon(13, ty, 18, icon, ql)
    c:Text(38, ty + 3, lw - 38 - 40, L[SHORT[j.way] or "Buy"] .. ": " .. j.n .. "x " .. nm .. (j.most and ", " .. L("at most %s", m(j.most)) or ""), 12, "text")
    c:Button(lw - 10, ty, 20, 18, "x", set(function() DK.Drop(j.id) end), { right = true, dim = true, tip = L["Take it off"] })
    ty = ty + 24
  end
  local at = Q.AuctionHelp.Open()
  local bw2 = c:Button(13, ty - 2, 0, 24, DK.leg and L["Stop the arrow"] or at and L["Start here"] or L["Lead me there"], set(function() if DK.leg then DK.Stop() else DK.Go() end end), { sel = not DK.leg and #jobs > 0 })
  c:Switch(lw - 45, ty + 2, DK.Auto(), set(function() DK.SetAuto(not DK.Auto()) end))
  c:Text(lw - 53, ty + 4, lw - 80 - bw2, L["Guide me at the auction house"], 12, "dim", { right = true })
  ly = ly + H + 8
  -- your trades
  local tr = DK.Trades()
  local TH = 40 + max(1, #tr) * 26
  c:Card(0, ly, lw, TH, { under = true })
  c:Text(13, ly + 11, lw * 0.5, L["Your trades"], 14, "accent")
  if #tr > 0 then c:Text(lw - 34, ly + 12, lw * 0.45, L["With what is left at today's price"], 12, "dim", { right = true }) end
  ty = ly + 35
  if #tr == 0 then c:Text(13, ty + 2, lw - 26, L["What you buy or put up with the window at the auction house shows up here until it's sold."], 12, "dim") end
  for i = #tr, 1, -1 do
    local e = tr[i]
    local s = DK.State(e)
    local nm, icon, ql = K.ItemLook(e.id)
    c:Rect(13, ty - 3, lw - 26, 1, "line")
    c:Icon(13, ty + 1, 18, icon, ql)
    c:Card(10, ty - 2, lw - 44, 23, { flat = true, item = e.id, tip = { e.own and L["Your own, not bought to trade"] or L("Paid %s, %s each", m(e.paid), m(e.paid / max(1, e.n))), e.target and L("Meant to be sold at %s", m(e.target)) or false, L("Sold %d of %d so far, for %s", e.sold, e.n, m(e.got)) } })
    c:Text(38, ty + 4, lw * 0.37 - 38, e.n .. "x " .. nm, 12, ql)
    c:Text(lw * 0.39, ty + 4, lw * 0.36, s.words, 12, s.color)
    c:Text(lw - 38, ty + 4, 90, (s.gain < 0 and "-" or "+") .. m(math.abs(s.gain)), 12, s.gain < 0 and RED or GREEN, { right = true })
    c:Button(lw - 10, ty, 20, 18, "x", set(function() DK.Forget(i) end), { right = true, dim = true, tip = L["Forget this trade"] })
    ty = ty + 26
  end
  ly = ly + TH + 8
  -- the plan
  if not cur then return ly end
  local x, d = w - pw, cur.d
  local P = plan(way, d, st)
  local nm, icon, ql = K.ItemLook(d.id)
  local py = y + 13
  c:Icon(x + 13, py, 34, icon, ql); c:Card(x + 10, py - 3, 40, 40, { flat = true, item = d.id })
  c:Text(x + 58, py + 1, pw - 70, nm, 14, ql)
  local _, hh = c:Text(x + 58, py + 19, pw - 70, P.head, 12, "text", { wrap = true, lines = 2 })
  py = py + max(44, 19 + hh + 8)
  if P.out then py = buyout(c, x, py, pw, P, st)
  else
    HM.Chart(c, x + 4, py, pw - 12, 138, d, { ahead = true, small = true })
    py = py + 146
    c:Rect(x + 13, py, pw - 26, 1, "line")
    local q = floor((pw - 26) / 3)
    for i, e in ipairs(P.nums) do c:Text(x + 13 + (i - 1) * q, py + 8, q - 5, e[1], 12, "dim"); c:Text(x + 13 + (i - 1) * q, py + 24, q - 3, e[2], 13, e[3] or "text") end
    c:Rect(x + 13, py + 46, pw - 26, 1, "line")
    py = py + 56
  end
  for i, s in ipairs(P.steps) do
    c:Round(x + 13, py - 1, 18, 18, "bg2", 1, "accent"); c:Text(x + 13, py + 2, 18, tostring(i), 12, "gold", { center = true })
    local _, h = c:Text(x + 39, py + 2, pw - 52, s, 12, "text", { wrap = true })
    py = py + max(20, h + 4) + 5
  end
  if P.note then local _, h = c:Text(x + 13, py, pw - 26, P.note, 12, "dim", { wrap = true }); py = py + h + 8 end
  -- how often it went well
  local v = P.odds / 100
  c:Rect(x + 13, py + 4, pw - 26, 8, RED, 0.35); c:Rect(x + 13, py + 4, (pw - 26) * v, 8, way == "sell" and "gold" or P.good and GREEN or RED)
  local _, rh = c:Text(x + 13, py + 19, pw - 26, P.risk, 12, "dim", { wrap = true })
  py = py + 19 + rh + 10
  local job = DK.Job(d.id)
  if job then
    c:Button(x + 13, py, pw - 26, 28, L["Take it off the trip"], set(function() DK.Drop(d.id) end)); py = py + 34
  elseif P.word then
    c:Button(x + 13, py, pw - 26, 30, at and P.word or P.word .. ": " .. L["lead me there"], set(function() if DK.Add(P.p) then DK.Go() end end), { sel = true, tip = L["Puts it on your trip and leads you to the auction house. Nothing is bought or put up without a click of yours there."] }); py = py + 35
    if not at then c:Button(x + 13, py, pw - 26, 24, L["Only put it on the trip"], set(function() DK.Add(P.p) end)); py = py + 30 end
  end
  c:Card(x, y, pw, py - y + 6, { under = true, line = way == "sell" and "gold" or way == "buy" and GREEN or way == "out" and ORANGE or RED })
  return max(ly, py + 14)
end
local function again() if HB.Shown("eco") and HB.St("eco").tab == "desk" then HB.Soon(0.1) end end
Q:On("QC_DESK", again); Q:On("BAG_UPDATE_DELAYED", again); Q:On("PLAYER_MONEY", again); Q:On("AUCTION_HOUSE_SHOW", again); Q:On("AUCTION_HOUSE_CLOSED", again)
