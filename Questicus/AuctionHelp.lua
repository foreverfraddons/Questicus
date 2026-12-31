-- The trading desk's window at the real auction house (user 2026-12-26: "the actual auction house to automate and guide the process as much as
-- possible"). It takes the list from Desk.lua, one thing after the other: asks the auction house for its offers by itself, works out how many are worth
-- it and what they cost together, or what to put yours up at, and goes on to the next. What costs you gold is one button: the game lets an addon
-- buy or sell only on a real click, and nothing here is ever bought for more than you said or put up without you.
-- It never presses anything of the auction house's own window: only C_AuctionHouse, and its answers. It hangs on it as a tab, with the desk opening from there
-- (user 2026-12-30: "need to be a tab attached to the AH window like Mefirst is, movable around the window that docks like a normal tab at the bottom and
-- remembers if was opened or closed last when visiting the auctioneer, show a notif number if new items to see").
local Q = Questicus
local L = Q.L
local T, D = Q.T, Q.Data
local MK, DK = Q.Market, Q.Desk
local AU = {}
Q.AuctionHelp = AU
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local W = 300
local CUT = 1 - MK.CUT
local WAIT = 8                           -- seconds for an answer
local GREEN, RED = { 0.5, 0.83, 0.54 }, { 1, 0.54, 0.44 }
local noTabYet = false                   -- the desk is tucked away and the window its tab hangs on isn't there yet
local open = false                       -- an auction house is open
local list, at = {}, 0                   -- what there is to do, and where we are
local cur                                -- { job, phase, rows, n, cost, unit, note, t, ... }
local win, board
local passed = {}                        -- [item] = true: not again by itself on this visit
local shut                               -- closed with the x, with no tab to bring it back: not again on this visit
local lock = 0                           -- (the button means something else now: a quick second click was meant for the one before)
local function A() return C_AuctionHouse end
local function now() return GetTime and GetTime() or 0 end
local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end
local function call(name, ...)
  local f = A() and A()[name]
  if not f then return nil end
  local ok, a, b = pcall(f, ...)
  if ok and not Q.Secret(a) then return a, b end
end
-- for what costs you something: did the call go through at all?
local function act(name, ...)
  local f = A() and A()[name]
  if not f then return false end
  local ok, a = pcall(f, ...)
  return ok, not Q.Secret(a) and a or nil
end
local function money(v) return Q.MarketPage.Money(v) end
local function exact(v) return Q.BuyTrip.Money(v) end
function AU.Open() return open end
function AU.State() return cur, list, at, win end
local draw

-- ------------------------------------------------------------------ what's in your bags
-- the first stack of it that can go into the auction house, and how many of it can be put up at once
local function place(id)
  local C = C_Container
  if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo and ItemLocation and ItemLocation.CreateFromBagAndSlot) then return nil end
  for b = 0, 5 do
    local ok, n = pcall(C.GetContainerNumSlots, b)
    for s = 1, ok and num(n) or 0 do
      local ok2, i = pcall(C.GetContainerItemInfo, b, s)
      if ok2 and type(i) == "table" and num(i.itemID) == id and not i.isBound and not i.isLocked then
        local loc = ItemLocation:CreateFromBagAndSlot(b, s)
        if call("IsSellItemValid", loc, false) ~= false then return loc, num(call("GetAvailablePostCount", loc)) or DK.Have(id) end
      end
    end
  end
end
local function vendorPrice(id) return D.db and D.db.iprice and D.db.iprice[id] and num(D.db.iprice[id][2]) or 0 end

-- ------------------------------------------------------------------ what you clicked for and nobody has answered yet
-- { kind = "buy" (goods), "bid" (one auction), "post", id, n, copper, price, hours, had = in your bags before the click, job, trade, me = the window's
-- entry it belongs to, t, from = the last drop of your gold before it, said = the game says it's done, err, failed, maybe = something failed, ours or
-- somebody else's, foreign = somebody else put up something, too, less = the last time your bags got emptier, low = how many were left then }. It stays
-- when the window or the auction house is closed: only your gold and your bags decide whether it happened, the game's word alone could be about somebody
-- else's click. As long as it is open there is nothing else to press.
-- Every drop of your gold and every "bought" of the game is written down, and one belongs to the other when the sum is right: yours that waits, yours
-- that was given up (its answer may still come), or somebody else's (another addon, the auction house's own window).
local pend
local late, theirs = {}, {}
local drops, wins = {}, {}               -- { v = copper, k = number, t }, { kind, id = auction, t }
local known, serial = nil, 0
local KEEP, GIVE = 300, 15
local watching
local look, go, phase, mine, watch
local function tally()
  local g, t = DK.Purse(), now()
  if known and g < known then serial = serial + 1; drops[#drops + 1] = { v = known - g, k = serial, t = t } end
  known = g
  for i = #drops, 1, -1 do if t - drops[i].t > 60 then table.remove(drops, i) end end
  for i = #wins, 1, -1 do if t - wins[i].t > 20 then table.remove(wins, i) end end
  for i = #late, 1, -1 do if t - late[i].gone > KEEP then table.remove(late, i) end end
  for i = #theirs, 1, -1 do if t - theirs[i].t > 60 then table.remove(theirs, i) end end
end
-- somebody else's purchase under way (goods: the game knows only one at a time, so "bought" may mean theirs)
local function others() for _, o in ipairs(theirs) do if o.kind == "buy" and now() - o.t < 20 then return true end end return false end
local function out(l, x) for i = #l, 1, -1 do if l[i] == x then table.remove(l, i) return true end end end
local function spent(p) local v = 0; for _, d in ipairs(drops) do if d.k > p.from then v = v + d.v end end return v end
local function booked(p)
  if p.kind == "post" then
    DK.Posted(p.id, p.n, p.price, p.hours, p.trade)
    Q:Print(L("Put up: %d %s at %s each.", p.n, DK.Name(p.id), exact(p.price)))
    if p.job then DK.Drop(p.id, p.job) end
  else
    DK.Bought(p.id, p.n, p.copper, p.job)
    Q:Print(L("Bought: %d %s for %s.", p.n, DK.Name(p.id), exact(p.copper)))
    p.job.n = max(0, p.job.n - p.n)
    if p.job.n < 1 then DK.Drop(p.id, p.job) end
  end
  -- (an answer that came late: the window may stand at the same thing again, or wait for something else)
  if not cur or pend or cur ~= p.me and not (p.job and cur.job.job == p.job) then return end
  if cur.phase == "quote" or cur.phase == "confirm" then mine("CancelCommoditiesPurchase") end
  if p.kind == "post" or p.job.n < 1 then go(1) return end
  cur.had = (cur.had or 0) + p.n
  look(L("%d bought, %d to go.", cur.had, p.job.n))
end
-- that one is through: w = the game's word for it, d = the gold for it
local function through(p, w, d)
  if w then out(wins, w) end
  if d then out(drops, d) end
  if out(theirs, p) then if pend and pend.maybe then pend.failed = true end return end
  if p == pend then pend = nil else out(late, p) end
  booked(p)
end
local function fits(p, w) return p.kind == w.kind and (p.kind ~= "bid" or p.auction == w.id) end
-- what's open, yours that waits first, then yours that was given up, the newest first, then somebody else's
local function waiting()
  local l = {}
  if pend and pend.kind ~= "post" and not pend.failed then l[1] = pend end
  for i = #late, 1, -1 do l[#l + 1] = late[i] end
  for _, o in ipairs(theirs) do l[#l + 1] = o end
  return l
end
-- one word of the game and what it belongs to. true = found
local function match()
  local l, t = waiting(), now()
  for _, w in ipairs(wins) do
    for _, p in ipairs(l) do
      if fits(p, w) then for _, d in ipairs(drops) do if d.k > p.from and d.v == p.copper then through(p, w, d) return true end end end
    end
  end
  -- (two at once, and the gold for both went in one)
  for i, w in ipairs(wins) do
    for j = i + 1, #wins do
      for _, p in ipairs(l) do
        for _, o in ipairs(l) do
          if p ~= o and fits(p, w) and fits(o, wins[j]) and p.copper and o.copper then
            for _, d in ipairs(drops) do if d.k > max(p.from, o.from) and d.v == p.copper + o.copper then local w2 = wins[j]; through(p, w, d); through(o, w2) return true end end
          end
        end
      end
    end
  end
  for _, w in ipairs(wins) do
    -- (a moment later the gold is gone, too: now a copper a piece may be missing)
    if t - w.t > 1 then
      local best, bd, off
      for _, p in ipairs(l) do
        if fits(p, w) and p.copper then for _, d in ipairs(drops) do local o = math.abs(d.v - p.copper); if d.k > p.from and o <= (p.n or 1) and (not off or o < off) then best, bd, off = p, d, o end end end
      end
      if best then through(best, w, bd) return true end
      for _, p in ipairs(l) do
        -- (one auction: the game names its number, there's nothing to doubt)
        if p.kind == "bid" and fits(p, w) then through(p, w) return true end
        -- (nobody else is buying and nothing else is open: it's ours, whatever else your gold went for at the same time)
        if p == pend and fits(p, w) and #late == 0 and not others() and spent(p) >= p.copper * 0.9 then drops = {}; through(p, w) return true end
      end
      -- (somebody else's, and nobody knows for how much: that's what is left over)
      for _, p in ipairs(theirs) do
        if fits(p, w) and not p.copper then
          local first
          for _, d in ipairs(drops) do if d.k > p.from and not first then first = d end end
          if first then through(p, w, first) return true end
        end
      end
    end
  end
end
local function settle()
  tally()
  for _ = 1, 20 do if not match() then break end end
  local p = pend
  if not p then return end
  local t = now()
  -- (single auctions go up one after the other: as long as your bags get emptier it's still at it)
  if p.kind == "post" then
    local have = DK.Have(p.id)
    if have < (p.low or p.had) then p.low, p.less = have, t end
  end
  local since = t - max(p.t, p.less or 0)
  if p.kind == "post" then
    if p.had - DK.Have(p.id) >= p.n and (p.said or since > 2 and not p.foreign) then pend = nil; booked(p) return end
  elseif not p.failed and not p.maybe and not p.said and since > 2 and not others() and spent(p) >= p.copper then
    -- (no word from the game, but the gold is gone. Not when it's just the sum of another one that is still open)
    local own = true
    for _, d in ipairs(drops) do if d.k > p.from and (t - d.t < 2 or d.v ~= p.copper and (function() for _, o in ipairs(waiting()) do if o ~= p and o.copper == d.v then return true end end end)()) then own = false end end
    if own then drops = {}; pend = nil; booked(p) return end
  end
  local note
  if p.failed then note = L["Somebody was faster - looking again."]
  elseif p.kind == "post" then
    local k = p.had - DK.Have(p.id)
    local quiet = p.said and t - max(p.said, p.less or 0) > 6 or p.err and t - max(p.err, p.less or 0) > 6
    -- (it took some of them)
    if quiet and k > 0 and k < p.n and p.said and not p.foreign then pend = nil; p.n = k; booked(p) return end
    if quiet then note = L["The auction house didn't take it - try again."] end
  -- (an error doesn't say what it's about: only a long silence after it does)
  elseif p.err and not p.said and since > GIVE and t - p.err > GIVE - 1 then note = L["That didn't work - asking again."] end
  local silent = not note and (since > 60 or p.kind ~= "post" and p.said and not others() and t - p.said > 8)
  if not (note or silent) then return end
  pend = nil
  -- (failed: unless that was the word for one given up before)
  if p.kind ~= "post" and (not p.failed or #late > 0) then p.gone, p.failed = t, nil; late[#late + 1] = p end
  if cur ~= p.me or not cur then return end
  if note then look(note)
  else phase("nothing", p.kind == "post" and L["No answer. Look under your auctions before you try again."] or L["No answer. Look in your mailbox before you buy more."]) end
end
local function soon() if not watching then watching = true; Q.After(0.5, watch) end end
function watch()
  watching = nil
  if pend or #wins > 0 and #late > 0 then soon(); settle() end
end
-- the game says something was bought
local function word(kind, id)
  if not pend and #late == 0 then
    for i, o in ipairs(theirs) do if o.kind == kind and (kind ~= "bid" or o.auction == id) then table.remove(theirs, i) break end end
    return
  end
  wins[#wins + 1] = { kind = kind, id = id, t = now() }
  if pend and pend.kind == kind and (kind ~= "bid" or pend.auction == id) then pend.said = pend.said or now() end
  settle()
  if #wins > 0 then soon() end
end
local function await(p)
  tally()
  if #late == 0 then drops, wins = {}, {} end
  p.t, p.from = now(), serial
  pend = p
  soon()
  phase(p.kind == "post" and "posting" or "paying")
end
function AU.Pending() return pend end
-- somebody else's clicks - the auction house's own window, another addon: theirs aren't ours. (ours: a call of this file is running)
local ours, hooked = false, false
local quoted                             -- what somebody else's purchase of goods comes to
function mine(name, ...)
  ours = true
  local ok, r = act(name, ...)
  ours = false
  return ok, r
end
local function hooks()
  if hooked or type(hooksecurefunc) ~= "function" or type(A()) ~= "table" then return end
  hooked = true
  local function on(name, fn) if type(A()[name]) == "function" then pcall(hooksecurefunc, A(), name, function(...) if not ours then fn(...) end end) end end
  -- (the game knows one purchase of goods at a time: another one begun, and the price we were told is no longer ours)
  local function lost() if cur and (cur.phase == "quote" or cur.phase == "confirm") then look(L["The offer is over - looking again."]) end end
  -- (what they buy, and for how much: yours isn't to be taken for it)
  local function buying(kind, copper, id) tally(); theirs[#theirs + 1] = { kind = kind, copper = copper, auction = id, t = now(), from = serial, n = 1 } end
  on("StartCommoditiesPurchase", function() quoted = nil; lost() end); on("CancelCommoditiesPurchase", lost)
  on("ConfirmCommoditiesPurchase", function() buying("buy", quoted); lost() end)
  on("PlaceBid", function(id, copper) buying("bid", num(copper), num(id)) end)
  for _, n in ipairs({ "PostCommodity", "PostItem", "ConfirmPostCommodity", "ConfirmPostItem" }) do on(n, function() if pend and pend.kind == "post" then pend.foreign = true end end) end
end
local function cancel() if cur and (cur.phase == "quote" or cur.phase == "confirm") then mine("CancelCommoditiesPurchase") end end

-- ------------------------------------------------------------------ asking
-- (a button that means something new isn't pressed by the click that was meant for the one before: it takes a moment before it can be used)
local PRESS = { buy = 0.7, sell = 0.7, really = 0.9, sure = 0.7, confirm = 0.5, nothing = 0.4, silent = 0.4 }
function phase(p, note)
  cur.phase, cur.t = p, now()
  if note ~= nil then cur.note = note or nil end
  if PRESS[p] then
    lock = max(lock, now() + PRESS[p])
    Q.After(PRESS[p] + 0.02, function() draw() end)
  end
  draw()
end
function look(note)
  local me = cur
  if not me then return end
  me.rows, me.total, me.more = nil, nil, 0
  phase("look", note)
  me.run = (me.run or 0) + 1
  local run, tries = me.run, 0
  local function ask()
    if cur ~= me or me.run ~= run or me.phase ~= "look" or not open then return end
    if pend then me.t = now(); Q.After(0.5, ask) return end
    -- (it takes one question at a time; the full scan after opening it goes first)
    if call("IsThrottledMessageSystemReady") == false then
      tries = tries + 1
      if tries < 200 then me.t = now(); Q.After(0.2, ask) return end
    end
    local key = call("MakeItemKey", me.job.id)
    if not key then phase("silent") return end
    me.key = key
    local info = call("GetItemKeyInfo", key)
    if type(info) == "table" and not Q.Secret(info.isCommodity) then me.goods = info.isCommodity and true or false end
    local order = Enum and Enum.AuctionHouseSortOrder
    if not act("SendSearchQuery", key, { { sortOrder = me.goods == false and (order and order.Buyout or 4) or (order and order.Price or 0), reverseSort = false } }, true) then phase("silent") return end
    me.t = now()
  end
  ask()
end
-- what the market takes for one now. A few pieces far under what it's worth are bait, or somebody's slip: they don't make the price. When a good
-- part of all there is stands there that cheap, the price has really fallen. rows = { { price, number of others }, ... }. worth: nil = what half of
-- them ask at most. Returns the price, how many there are, and that worth
function AU.Going(rows, worth)
  local all = 0
  for _, r in ipairs(rows) do all = all + r[2] end
  if all < 1 then return nil end
  if not worth then
    local sum = 0
    for _, r in ipairs(rows) do sum = sum + r[2]; if sum >= all / 2 then worth = r[1] break end end
  end
  local under = 0
  for _, r in ipairs(rows) do if r[1] < worth * 0.5 then under = under + r[2] end end
  local from = under > 0 and under <= max(5, all * 0.15) and under < all and worth * 0.5 or 0
  local rest = from > 0 and all - under or all
  local least, sum = min(max(2, rest * 0.02), rest), 0
  for _, r in ipairs(rows) do
    if r[2] > 0 and r[1] >= from then sum = sum + r[2]; if sum >= least then return r[1], all, worth end end
  end
end
-- the offers are there: what to do with them
local function plan()
  local j, me = cur.job, cur
  local rows = me.rows
  if j.way == "sell" then
    local loc, can = place(j.id)
    if not loc then phase("nothing", L["It isn't in your bags."]) return end
    me.loc = loc
    local d, e = MK.by[j.id], j.trade
    -- (put up in the meantime)
    if e and e.left < 1 then go(1) return end
    local worth = d and d.u or e and e.target or d and d.c
    local p, _, middle = AU.Going(rows, worth)
    me.n = min(me.want or j.n, can or j.n, DK.Have(j.id))
    if me.n < 1 then phase("nothing", L["It isn't in your bags."]) return end
    -- (only yours are there: your own price again. Nobody sells it: what it usually costs)
    local own
    for _, r in ipairs(rows) do if r.own and r[2] < 1 then own = r[1] break end end
    local unit = p or own or d and (d.kind == "sell" and d.c or d.u) or e and e.target
    if not unit then phase("nothing", L["Nobody sells it, and its usual price isn't known: put it up yourself."]) return end
    -- (bought to put it up again: your price, or just what others ask who came in the meantime)
    if e and e.out and e.target then unit = p and p < e.target and p or e.target end
    me.unit = max(1, floor(unit))
    me.hours = (e and not e.out) and 24 or 12
    -- far too cheap? Then one click isn't enough
    local net, paid = me.unit * CUT, e and e.paid > 0 and e.n > 0 and e.paid / e.n or nil
    me.low = net <= vendorPrice(j.id) and L["A vendor pays as much: sell it there."]
      or paid and net < paid * 0.8 and L("Careful: you paid %s for one.", exact(paid))
      or worth and me.unit < worth * 0.6 and L("Careful: far under its usual price of %s.", exact(worth))
      or not worth and p and middle and me.unit < middle * 0.6 and L("Careful: half of them cost %s or more.", exact(middle)) or nil
    phase("sell")
    return
  end
  -- buying: everything up to your price, as many as you wanted, as far as your gold goes
  if j.job ~= DK.Job(j.id) or j.job.n < 1 then go(1) return end
  j.n = j.job.n
  local cost, n = 0, 0
  local purse = DK.Purse()
  local cheapest
  for _, r in ipairs(rows) do
    if r[2] > 0 then
      cheapest = cheapest or r[1]
      if r[1] > j.most then break end
      if me.goods then
        local k = min(j.n - n, r[2], floor((purse - cost) / r[1]))
        if k <= 0 then break end
        n, cost = n + k, cost + k * r[1]
        r.take = k
      elseif r[2] <= j.n and r[3] <= purse then
        -- (whole auctions, one a click)
        n, cost, me.auction = r[2], r[3], r
        r.take = r[2]
        break
      end
    end
  end
  me.n, me.cost, me.least = n, cost, cheapest
  -- (buying out to put up again: what is really on sale has the last word, not the scan the plan came from. No profit in it: nothing is bought)
  if j.way == "out" and n > 0 then
    local ok, at, left = DK.StillPays(j.job, rows, me.goods and n or nil)
    if not ok then
      me.n = 0
      phase("nothing", left and L("No profit in it any more: the next one after yours costs %s. Nothing more is bought.", exact(left)) or L["No profit in it any more. Nothing more is bought."])
      return
    end
    j.target, j.job.target = at, at
  end
  if n < 1 then
    phase("nothing", (me.had or 0) > 0 and L["No more of them at your price."] or cheapest and cheapest > j.most and L("The cheapest costs %s now: over your %s.", exact(cheapest), exact(j.most)) or cheapest and L["Not enough gold for one."] or L["None is on sale right now."])
    return
  end
  phase("buy")
end
AU.Plan = plan
-- (of a price, how many are yours: a line can hold yours and others')
local function yours(r, q)
  local k = num(r.numOwnerItems)
  if k then return min(q, max(0, k)) end
  return not Q.Secret(r.containsOwnerItem) and r.containsOwnerItem and q or 0
end
local function read()
  local me = cur
  if not me or me.phase ~= "look" then return end
  local id, rows = me.job.id, {}
  if me.goods then
    local n = num(call("GetNumCommoditySearchResults", id)) or 0
    for i = 1, n do
      local r = call("GetCommoditySearchResultInfo", id, i)
      local p, q = type(r) == "table" and num(r.unitPrice), type(r) == "table" and num(r.quantity)
      if p and q and p > 0 and q > 0 then local k = yours(r, q); rows[#rows + 1] = { p, q - k, own = k > 0 and k or nil } end
    end
    -- (a long list comes in pieces: only as far as it matters)
    local last = rows[#rows]
    if last and call("HasFullCommoditySearchResults", id) == false and me.more < 10 and me.job.most and last[1] <= me.job.most and A().RequestMoreCommoditySearchResults then
      me.more, me.t = me.more + 1, now()
      act("RequestMoreCommoditySearchResults", id)
      return
    end
  else
    local n = num(call("GetNumItemSearchResults", me.key)) or 0
    for i = 1, n do
      local r = call("GetItemSearchResultInfo", me.key, i)
      local all, q = type(r) == "table" and num(r.buyoutAmount), type(r) == "table" and (num(r.quantity) or 1)
      if all and all > 0 and num(r.auctionID) then local k = yours(r, q) > 0; rows[#rows + 1] = { ceil(all / q), k and 0 or q, all, id = r.auctionID, own = k and q or nil } end
    end
  end
  table.sort(rows, function(a, b) return a[1] < b[1] end)
  me.rows, me.at = rows, now()
  local keep = {}
  for _, r in ipairs(rows) do if r[2] > 0 then keep[#keep + 1] = { r[1], r[2] } end end
  DK.Seen(id, keep)
  plan()
end
Q:On("COMMODITY_SEARCH_RESULTS_UPDATED", function(id) if cur and cur.phase == "look" and not pend and num(id) == cur.job.id then cur.goods = true; read() end end)
Q:On("COMMODITY_SEARCH_RESULTS_ADDED", function(id) if cur and cur.phase == "look" and not pend and num(id) == cur.job.id then cur.goods = true; read() end end)
local function items(key) if cur and cur.phase == "look" and not pend and type(key) == "table" and num(key.itemID) == cur.job.id then cur.goods, cur.key = false, key; read() end end
Q:On("ITEM_SEARCH_RESULTS_UPDATED", items)
Q:On("ITEM_SEARCH_RESULTS_ADDED", items)

-- ------------------------------------------------------------------ on to the next one
-- by: 1 = the next, 0 = begin; done = this one is off the list
function go(by, done)
  local j = cur and cur.job
  if j then passed[j.id] = true end          -- (had its turn on this visit)
  if j and done and j.job then DK.Drop(j.id, j.job) end
  at = at + by
  cur = nil
  local nx = list[at]
  if not nx then draw() return end
  cur = { job = nx, phase = "look" }
  look()
end
AU.OLD = 45                              -- seconds after which offers are asked for again before anything is done with them
local function button()
  local me = cur
  if not me or pend or now() < lock then return end
  local j, p = me.job, me.phase
  if p == "silent" then look() return end
  -- (not in your bags: off the list; too dear or none there now: it stays for the next visit)
  if p == "nothing" then go(1, j.way == "sell") return end
  if not PRESS[p] then return end
  if p ~= "confirm" and now() - (me.at or 0) > AU.OLD then look(L["The offers were old - looking again."]) return end
  if call("IsThrottledMessageSystemReady") == false then lock = now() + 0.3; me.note = L["The auction house is busy: click again in a moment."]; draw(); Q.After(0.32, function() draw() end) return end
  -- (bought in the meantime after all - an answer that came late -, or taken off the list)
  if (p == "buy" or p == "confirm") and (j.job ~= DK.Job(j.id) or me.n > j.job.n) then cancel(); look() return end
  if p == "buy" then
    if me.goods then
      -- (first click: the auction house says what it costs together; second one: bought)
      phase("quote", false)
      if not mine("StartCommoditiesPurchase", j.id, me.n) then look(L["That didn't work - asking again."]) end
    else
      local a = me.auction
      await({ kind = "bid", id = j.id, n = a[2], copper = a[3], job = j.job, me = me, auction = a.id })
      if not mine("PlaceBid", a.id, a[3]) then pend = nil; look(L["That didn't work - asking again."]) end
    end
  elseif p == "confirm" then
    await({ kind = "buy", id = j.id, n = me.n, copper = me.total, job = j.job, me = me })
    if not mine("ConfirmCommoditiesPurchase", j.id, me.n) then pend = nil; mine("CancelCommoditiesPurchase"); look(L["That didn't work - asking again."]) end
  elseif p == "sell" and me.low then phase("really")
  else
    -- (what lies in that slot now?)
    local loc = place(j.id)
    if not loc or DK.Have(j.id) < me.n then plan() return end
    local time, sure = me.hours == 24 and 2 or 1, p == "sure"
    local goods = call("GetItemCommodityStatus", loc) == (Enum and Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Commodity or 2)
    await({ kind = "post", id = j.id, n = me.n, price = me.unit, hours = me.hours, had = DK.Have(j.id), job = j.job, trade = j.trade, me = me })
    local ok, ask
    if goods then ok, ask = mine(sure and "ConfirmPostCommodity" or "PostCommodity", loc, time, me.n, me.unit)
    else ok, ask = mine(sure and "ConfirmPostItem" or "PostItem", loc, time, me.n, nil, me.unit) end
    if not ok then pend = nil; phase("sell", L["That didn't work - try again."])
    -- (the game wants to hear it twice)
    elseif ask == true and not sure then pend = nil; phase("sure", L["The game asks once more: is this really what you want?"]) end
  end
end
AU.Click = button

-- ------------------------------------------------------------------ the answers
Q:On("COMMODITY_PRICE_UPDATED", function(_, total)
  local me = cur
  total = num(total)
  if not me or me.phase ~= "quote" and me.phase ~= "confirm" then quoted = total return end
  if not total or me.phase == "confirm" and total == me.total then return end
  -- (never more than the offers you saw come to, a copper a piece for rounding; and what costs less than the cheapest of them isn't this purchase)
  if total > me.cost + me.n or total > me.n * me.job.most or total > DK.Purse() or total < me.n * me.least - me.n then
    mine("CancelCommoditiesPurchase")
    look(L["The price changed in the meantime - looking again."])
    return
  end
  me.total = total
  phase("confirm", false)
end)
Q:On("COMMODITY_PRICE_UNAVAILABLE", function() if cur and (cur.phase == "quote" or cur.phase == "confirm") then mine("CancelCommoditiesPurchase"); look(L["Somebody was faster - looking again."]) end end)
Q:On("COMMODITY_PURCHASE_SUCCEEDED", function() word("buy") end)
Q:On("COMMODITY_PURCHASE_FAILED", function()
  if pend and pend.kind == "buy" then
    if others() then pend.maybe = true else pend.failed = true; settle() end
  else for i, o in ipairs(theirs) do if o.kind == "buy" then table.remove(theirs, i) break end end end
end)
Q:On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(id) word("bid", num(id)) end)
Q:On("AUCTION_HOUSE_AUCTION_CREATED", function() if pend and pend.kind == "post" then pend.said = pend.said or now(); settle() end end)
-- (an error doesn't say what it's about: your gold and your bags have the last word)
Q:On("AUCTION_HOUSE_SHOW_ERROR", function()
  if pend then pend.err = pend.err or now()
  elseif cur and cur.phase == "quote" then mine("CancelCommoditiesPurchase"); look(L["That didn't work - asking again."]) end
end)
-- nothing heard: said, with a button to ask again
local function overdue()
  local me = cur
  if not me or not open or pend then return end
  local late = now() - me.t
  if me.phase == "look" and late > WAIT then phase("silent")
  elseif me.phase == "quote" and late > WAIT then mine("CancelCommoditiesPurchase"); look(L["That didn't work - asking again."])
  elseif me.phase == "confirm" and late > 25 then mine("CancelCommoditiesPurchase"); look(L["The offer is over - looking again."]) end
end

-- ------------------------------------------------------------------ what you have seen of it
-- DK.Cfg().shown["sell:123"] = when: that suggestion was in the open desk. Forgotten when it isn't one any more, so it's new when it comes back;
-- one to sell only after a day (it was in the bank, or its price went up and down)
local function key(j) return j.way .. ":" .. j.id end
local function shown() local c = DK.Cfg(); if type(c.shown) ~= "table" then c.shown = {} end return c.shown end
function AU.New()
  local seen, q, n = shown(), DK.Queue(), 0
  local t = GetServerTime and GetServerTime() or 0
  local now1 = {}
  for _, j in ipairs(q) do now1[key(j)] = true; if seen[key(j)] then seen[key(j)] = t else n = n + 1 end end
  -- (while the prices are being worked out, not all of it is there yet)
  if next(MK.by) and not MK.Busy() then for k, was in pairs(seen) do if not now1[k] and not (type(k) == "string" and k:sub(1, 5) == "sell:" and t - (tonumber(was) or 0) < 86400) then seen[k] = nil end end end
  return n
end
local function saw(l) local seen = shown(); for _, j in ipairs(l) do seen[key(j)] = GetServerTime and GetServerTime() or 0 end end

-- ------------------------------------------------------------------ the tab
local tab
local TW, TH, GAP = 36, 82, 3
local EDGE = { right = true, left = true, top = true, bottom = true }
local function frame() local f = _G.AuctionHouseFrame; return f and f.IsShown and f:IsShown() and num(f:GetLeft()) and f or nil end
-- a frame's edges, seen from the auction house's top left corner, in its own units: left, right, top, bottom (down is minus)
local function edges(f, ah)
  local ok, l, r, t, b, s = pcall(function() return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom(), f:GetEffectiveScale() end)
  l, r, t, b, s = ok and num(l), ok and num(r), ok and num(t), ok and num(b), ok and num(s)
  if not (l and r and t and b and s) then return nil end
  local u = num(ah:GetEffectiveScale()) or 1
  local k, x0, y0 = s / (u > 0 and u or 1), num(ah:GetLeft()) or 0, num(ah:GetTop()) or 0
  return l * k - x0, r * k - x0, t * k - y0, b * k - y0
end
-- what hangs from the bottom or sticks out of the top already: { { left, right, top, bottom, frame }, ... }
local function neighbours(edge, ah, w, h)
  local out, seen = {}, 0
  local function look(f, depth)
    if seen > 400 or type(f) ~= "table" or f == tab or f == win then return end
    seen = seen + 1
    if f.IsForbidden and f:IsForbidden() or not f:IsVisible() then return end
    local l, r, t, b = edges(f, ah)
    if l then
      local hangs
      if edge == "bottom" then hangs = b < -h - 10 and t < -h + 14 and t > -h - 14 else hangs = t > 10 and b > -14 and b < 14 end
      if hangs and t - b >= 14 and t - b <= 60 and r - l >= 20 and r - l <= 260 and r > 0 and l < w + 200 then out[#out + 1] = { l, r, t, b, f } return end
    end
    if depth < 2 and f.GetChildren then for _, c in ipairs({ f:GetChildren() }) do look(c, depth + 1) end end
  end
  pcall(look, ah, 0)
  if _G.MeFirstTab then pcall(look, _G.MeFirstTab, 2) end
  return out
end
-- the free place next to where you want it, `size` long, from lo to hi; { { from, to }, ... } is taken
local function freeAt(want, size, lo, hi, taken)
  local function free(x) for _, n in ipairs(taken) do if x < n[2] + GAP - 0.5 and x + size > n[1] - GAP + 0.5 then return false end end return true end
  hi = hi - size
  if hi < lo then return nil end
  want = max(lo, min(hi, want))
  if free(want) then return want end
  local best
  for _, n in ipairs(taken) do
    for _, x in ipairs({ n[2] + GAP, n[1] - GAP - size }) do
      if x >= lo - 0.5 and x <= hi + 0.5 and free(x) and (not best or math.abs(x - want) < math.abs(best - want)) then best = x end
    end
  end
  return best
end
-- where you put it: an edge, and how far along it; at first at the end of the row at the bottom
local function spot()
  local s = Q.Hub.Cfg().tradeTab
  if type(s) == "table" and EDGE[s.edge] and num(s.at) then return s.edge, num(s.at) end
  return "bottom", nil
end
local function dress(edge)
  local flat = edge == "bottom" or edge == "top"
  local isOpen = win and win:IsShown() and true or false
  local lit = tab.over or isOpen
  tab.icon:SetShown(not flat)
  tab.label:SetShown(flat)
  tab.label:SetTextColor(unpack(lit and T.c.text or T.c.dim))
  tab.line:ClearAllPoints()
  if flat then
    local at = edge == "bottom" and "BOTTOM" or "TOP"
    tab.line:SetPoint(at .. "LEFT", 6, 0); tab.line:SetPoint(at .. "RIGHT", -6, 0); tab.line:SetHeight(2)
  else
    local at = edge == "right" and "RIGHT" or "LEFT"
    tab.line:SetPoint("TOP" .. at, 0, -6); tab.line:SetPoint("BOTTOM" .. at, 0, 6); tab.line:SetWidth(2)
  end
  tab.line:SetShown(isOpen)
  local n = isOpen and 0 or tab.new or 0
  tab.badge:SetShown(n > 0)
  tab.count:SetText(n > 0 and (n > 99 and "99+" or tostring(n)) or "")
  tab.badge:SetSize(n > 9 and 28 or 20, 18)
  tab.badge:ClearAllPoints()
  if flat then tab.badge:SetPoint("RIGHT", -7, 0) else tab.badge:SetPoint("BOTTOM", 0, 10) end
end
-- the tab at its place, and the window at the tab
local function dock()
  local ah = frame()
  if not (tab and ah) then return false end
  local w, h = num(ah:GetWidth()) or 0, num(ah:GetHeight()) or 0
  local u, s = UIParent, num(ah:GetEffectiveScale()) or 1
  local k = (num(u:GetEffectiveScale()) or 1) / (s > 0 and s or 1)
  local right = (num(u:GetWidth()) or 0) * k - (num(ah:GetLeft()) or 0)      -- (the screen's right edge, its left one is -GetLeft)
  local left = -(num(ah:GetLeft()) or 0)
  local edge, at = spot()
  local flat = edge == "bottom" or edge == "top"
  tab.edge = edge
  tab:ClearAllPoints()
  local x, th
  if flat then
    local list = neighbours(edge, ah, w, h)
    local like = list[1]
    for _, n in ipairs(list) do if n[5] == (type(ah.Tabs) == "table" and ah.Tabs[1] or ah.BuyTab) then like = n end end
    th = like and max(22, min(40, like[3] - like[4])) or 30
    local tw = ceil((num(tab.label:GetStringWidth()) or 80) + 14 + 36)
    if not at then at = 12; for _, n in ipairs(list) do at = max(at, n[2] + GAP) end end
    x = freeAt(at, tw, max(0, left), min(w, right), list) or freeAt(w, tw, max(0, left), right, list) or max(0, min(at, w - tw))
    tab:SetSize(tw, th)
    if edge == "bottom" then tab:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", x, like and max(-8, min(4, like[3] + h)) or 2)
    else tab:SetPoint("BOTTOMLEFT", ah, "TOPLEFT", x, -2) end
    x = max(max(0, left), min(x + tw / 2 - W / 2, min(w, right) - W))
  else
    -- (MeFirst sits on the side, too: under its tab, and outside of its drawer when that is open)
    local taken, out = {}, 0
    local m = _G.MeFirstTab
    if m and m.IsVisible and m:IsVisible() then
      local l, r, t, b = edges(m, ah)
      if l and edge == "right" and l > w - 10 then taken[1], out = { -t, -b }, max(0, l - w + 2)
      elseif l and edge == "left" and r < 10 then taken[1], out = { -t, -b }, max(0, -r + 2) end
      if out < 20 then out = 0 else taken = {} end
    end
    local y = freeAt(at or 60, TH, 0, max(TH, h), taken) or max(0, min(at or 60, h - TH))
    tab:SetSize(TW, TH)
    if edge == "right" then tab:SetPoint("TOPLEFT", ah, "TOPRIGHT", out - 2, -y); x = w + out + TW - 2
    else tab:SetPoint("TOPRIGHT", ah, "TOPLEFT", 2 - out, -y); x = -out - TW + 2 - W end
    th = y
  end
  if win and win:IsShown() then
    if win.docked ~= ah then win:SetParent(ah); win:SetFrameStrata("DIALOG"); win.docked = ah end
    win:ClearAllPoints()
    if edge == "bottom" then win:SetPoint("BOTTOMLEFT", ah, "BOTTOMLEFT", x, 1)
    elseif edge == "top" then win:SetPoint("TOPLEFT", ah, "TOPLEFT", x, -1)
    -- (outside, over what EyeKneed hangs there; no room on the screen: over the auction house)
    elseif edge == "right" then win:SetPoint("TOPLEFT", ah, "TOPLEFT", x + W <= right and x or min(w, right - TW) - W, -th)
    else win:SetPoint("TOPLEFT", ah, "TOPLEFT", x >= left and x or max(0, left + TW), -th) end
  end
  dress(edge)
  return true
end
AU.Dock = dock
local function follow()
  local d, ah = tab.drag, frame()
  local x, y = GetCursorPosition()
  x, y = num(x), num(y)
  if not (d and ah and x and y) then return end
  local s = num(ah:GetEffectiveScale()) or 1
  x, y = x / s - num(ah:GetLeft()), y / s - num(ah:GetTop())
  -- (a still hand moves nothing)
  if not d.going then
    if not d.x then d.x, d.y = x, y end
    if math.abs(x - d.x) < 5 and math.abs(y - d.y) < 5 then return end
    d.going, tab.moved = true, true
    GameTooltip:Hide()
  end
  local w, h = num(ah:GetWidth()) or 0, num(ah:GetHeight()) or 0
  local cx, cy = max(0, min(w, x)), max(-h, min(0, y))
  local function far(px, py) return math.sqrt((x - px) ^ 2 + (y - py) ^ 2) end
  local way = { right = far(w, cy), left = far(0, cy), top = far(cx, 0), bottom = far(cx, -h) }
  local best = tab.edge or "bottom"
  -- (a little stickiness at the corners)
  for _, e in ipairs({ "bottom", "right", "left", "top" }) do if way[e] < way[best] - (best == tab.edge and 12 or 0) then best = e end end
  local flat = best == "bottom" or best == "top"
  Q.Hub.Cfg().tradeTab = { edge = best, at = floor(max(0, flat and x - (num(tab:GetWidth()) or 100) / 2 or -y - TH / 2) + 0.5) }
  dock()
end
local function buildTab()
  tab = CreateFrame("Button", "QuesticusTradeTab", UIParent)
  tab:SetClampedToScreen(true)
  tab.drag, tab.moved, tab.over, tab.new = false, false, false, 0
  T.RFill(tab, T.c.bg, 6)
  T.Border(tab, T.c.accent, 6)
  tab.icon = tab:CreateTexture(nil, "ARTWORK")
  tab.icon:SetSize(24, 24); tab.icon:SetPoint("TOP", 0, -10)
  T.Pic(tab.icon, Q.MEDIA .. "i_questicus", nil, true)
  tab.icon:SetVertexColor(T.c.accent[1], T.c.accent[2], T.c.accent[3])
  tab.label = T.Text(tab, 13, T.c.text)
  tab.label:SetPoint("LEFT", 14, 0)
  tab.label:SetWordWrap(false)
  tab.label:SetText(L["Trading desk"])
  tab.line = tab:CreateTexture(nil, "OVERLAY")
  tab.line:SetColorTexture(T.c.accent[1], T.c.accent[2], T.c.accent[3], 1)
  tab.badge = CreateFrame("Frame", nil, tab)
  T.RFill(tab.badge, T.c.gold, 4)
  tab.count = T.Text(tab.badge, 12, { 0.08, 0.07, 0.06 })
  tab.count:SetPoint("CENTER", 0, 0)
  tab:RegisterForClicks("LeftButtonUp")
  tab:SetScript("OnClick", function(s)
    if s.moved then s.moved = false return end      -- (let go after moving it)
    AU.Toggle()
  end)
  tab:SetScript("OnMouseDown", function(s, b) if b == "LeftButton" then s.moved = false; s.drag = {} end end)
  tab:SetScript("OnMouseUp", function(s) s.drag = false end)
  tab:SetScript("OnHide", function(s) s.drag, s.moved, s.over = false, false, false end)
  tab:SetScript("OnEnter", function(s)
    s.over = true; dress(s.edge or "bottom")
    if s.drag then return end
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Trading desk"], 1, 1, 1)
    local n = win and win:IsShown() and 0 or s.new or 0
    if n > 0 then GameTooltip:AddLine(n == 1 and L["1 new suggestion"] or L("%d new suggestions", n), T.c.gold[1], T.c.gold[2], T.c.gold[3]) end
    GameTooltip:AddLine(L["Click: open it or tuck it away. Drag: move the tab round the auction house."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  tab:SetScript("OnLeave", function(s) s.over = false; dress(s.edge or "bottom"); GameTooltip:Hide() end)
  local t = 0
  tab:SetScript("OnUpdate", function(s, dt)
    if s.drag then
      if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then s.drag = false else follow() end
      return
    end
    -- (other tabs come and go, MeFirst's drawer opens)
    t = t + dt
    if t > 0.5 then t = 0; dock() end
  end)
  tab:Hide()
end
-- the tab there, with its number
local function showTab()
  local ah = frame()
  if not ah then if tab then tab:Hide() end return false end
  if not tab then buildTab() end
  tab:SetParent(ah)
  tab:SetFrameStrata("HIGH")
  -- (what the market suggests is worked out after a login, too)
  MK.Ready()
  tab.new = AU.New()
  tab:Show()
  dock()
  return true
end

-- ------------------------------------------------------------------ the window
local put
local function build()
  win = CreateFrame("Frame", "QuesticusTrade", UIParent)
  win.docked = false
  win:SetSize(W, 260)
  win:SetFrameStrata("DIALOG")
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(s) if not s.docked then s:StartMoving() end end)
  win:SetScript("OnDragStop", function(s)
    if s.docked then return end
    s:StopMovingOrSizing()
    local x, y = num(s:GetLeft()), num(s:GetTop())
    if x and y then Q.Hub.Cfg().trade = { x, y } end
  end)
  T.RFill(win, T.c.bg, 6)
  T.Border(win, T.c.accent, 6)
  board = T.Kit.New(win, W - 24)
  board.nobar = true
  board.scroll:SetPoint("TOPLEFT", 12, -10); board.scroll:SetPoint("BOTTOMRIGHT", -12, 8)
  local t = 0
  win:SetScript("OnUpdate", function(_, dt) t = t + dt; if t > 0.5 then
      t = 0
      overdue()
      -- (the auction house's own window came late: to its tab)
      if not win.docked and frame() and showTab() then put() end
    end
  end)
  win:Hide()
end
-- at its tab. With no window of the auction house to hang on (another addon shows its own): beside it, no room there: at the right edge of the screen
function put()
  if tab and tab:IsShown() and dock() then return end
  if win.docked then win:SetParent(UIParent); win:SetFrameStrata("DIALOG"); win.docked = false end
  win:ClearAllPoints()
  local p = Q.Hub.Cfg().trade
  local u = UIParent
  if type(p) == "table" and num(p[1]) and num(p[2]) then win:SetPoint("TOPLEFT", u, "BOTTOMLEFT", p[1], p[2]) return end
  local f = _G.AuctionHouseFrame
  local k = f and f.GetEffectiveScale and (f:GetEffectiveScale() or 1) / (u:GetEffectiveScale() or 1) or 1
  local far, top = f and num(f:GetRight()), f and num(f:GetTop())
  if far and top then
    far, top = far * k, top * k
    for _, n in ipairs({ "EyeKneedShop" }) do
      local o = _G[n]
      local r = o and o.IsShown and o:IsShown() and num(o:GetRight())
      if r then far = max(far, r * (o:GetEffectiveScale() or 1) / (u:GetEffectiveScale() or 1)) end
    end
    if far + W + 14 <= (u:GetWidth() or 0) then win:SetPoint("TOPLEFT", u, "BOTTOMLEFT", far + 8, top) return end
  end
  win:SetPoint("RIGHT", u, "RIGHT", -10, 0)
end
local WORD = { sell = "Sell", buy = "Buy", out = "Buy out" }
function draw()
  if not win or not win:IsShown() then return end
  local c, w = board, W - 24
  c:Begin()
  local y = 0
  c:Text(0, y + 2, w - 60, L["Trading desk"], 13, "accent")
  if cur then c:Text(w - 28, y + 3, 60, at .. "/" .. #list, 12, "dim", { right = true }) end
  c:Button(w, y, 20, 18, "x", function() AU.Close(true) end, { right = true, dim = true, tip = win.docked and L["Tuck it away: the tab brings it back"] or L["Close it for this visit"] })
  y = y + 26
  if not cur then
    local _, h = c:Text(0, y, w, (DK.fresh or 0) > 0 and L["All done. What you bought comes by mail: EverArrow leads you to the mailbox when you close the auction house."] or #list == 0 and L["Nothing to do here right now."] or L["All done here."], 12, "text", { wrap = true })
    y = y + h + 8
    c:Button(0, y, w, 28, L["Close"], function() AU.Close(true) end)
    y = y + 36
  else
    local me = cur
    local j, p = me.job, me.phase
    local nm, icon, ql = T.Kit.ItemLook(j.id)
    c:Icon(1, y + 1, 32, icon, ql)
    c:Card(0, y, 34, 34, { flat = true, item = j.id })
    c:Text(43, y + 2, w - 43, L[WORD[j.way]] .. ": " .. nm, 13, ql)
    local sub
    if j.way == "sell" then sub = j.trade and (j.trade.out and L["Bought to put it up again"] or L["Your trade: it's time"]) or j.auto and L["In your bags, and far over its usual price"] or L("%d of your %d", me.n or j.n, DK.Have(j.id))
    else sub = L("Up to %d, none over %s", j.n, money(j.most)) end
    c:Text(43, y + 19, w - 43, sub, 12, "dim")
    y = y + 44
    -- the offers
    if me.rows and #me.rows > 0 and p ~= "look" then
      c:Text(0, y, w * 0.5, L["Offers now"], 12, "dim"); c:Text(w, y, w * 0.45, L["On sale"], 12, "dim", { right = true }); y = y + 17
      local shown = 0
      for _, r in ipairs(me.rows) do
        if shown >= 5 then break end
        shown = shown + 1
        local mine = r.take or r.own
        if r.take then c:Rect(-4, y - 2, w + 8, 17, "accent", 0.16) end
        c:Text(0, y, w * 0.6, exact(r[1]), 12, r.take and "gold" or "text")
        c:Text(w, y, w * 0.55, (r.own and L["yours"] .. " " .. r.own .. (r[2] > 0 and " + " or "") or r.take and r.take < r[2] and r.take .. " / " or "") .. (r[2] > 0 and r[2] or ""), 12, mine and "gold" or "dim", { right = true })
        y = y + 17
      end
      y = y + 7
    end
    local function row(a, b, k) c:Text(0, y, w * 0.6, a, 12, "dim"); c:Text(w, y, w * 0.55, b, 12, k or "text", { right = true }); y = y + 17 end
    local word, on = nil, true
    if p == "look" then word, on = pend and L["Waiting for the answer..."] or L["Asking the auction house..."], false
    elseif p == "silent" then word = L["Ask again"]; me.note = L["The auction house doesn't answer."]
    elseif p == "nothing" then word = at < #list and L["On to the next"] or L["Done"]
    elseif p == "buy" or p == "quote" or p == "confirm" or p == "paying" then
      row(L("%d together", me.n), exact(me.total and p ~= "buy" and p ~= "quote" and me.total or me.cost))
      row(L["Your gold after it"], exact(DK.Purse() - (me.total and p ~= "buy" and p ~= "quote" and me.total or me.cost)))
      if j.target then row(L["Sell it later at"], exact(j.target), GREEN) end
      if p == "buy" then word = me.goods and L("Buy %d: get the price", me.n) or L("Buy %d for %s", me.n, exact(me.cost))
      elseif p == "quote" then word, on = L["Getting the price..."], false
      elseif p == "confirm" then word = L("Yes, buy %d for %s", me.n, exact(me.total))
      else word, on = L["Buying..."], false end
    else
      -- how many: a few, or all of them
      local have = DK.Have(j.id)
      if j.way == "sell" and (p == "sell" or p == "really") and have > j.n then
        local bx = 0
        for _, n in ipairs({ j.n, have }) do
          local label = n == have and L("All %d", n) or tostring(n)
          bx = bx + c:Button(bx, y, 0, 22, label, function() if cur ~= me or pend then return end me.want, me.note = n, nil; plan() end, { sel = me.n == n, tip = n < have and L["A few at a time: too many at once push the price down"] or nil }) + 5
        end
        y = y + 30
      end
      row(L["Price of one"], exact(me.unit))
      row(L("You get for %d", me.n), exact(me.unit * me.n * CUT), GREEN)
      local fee = me.loc and num(me.goods and call("CalculateCommodityDeposit", j.id, me.hours == 24 and 2 or 1, me.n) or call("CalculateItemDeposit", me.loc, me.hours == 24 and 2 or 1, me.n))
      if fee and fee > 0 then row(L["Deposit"], exact(fee)) end
      row(L["Time"], L("%d hours", me.hours))
      local e = j.trade
      if e and e.paid > 0 and e.n > 0 then local g = me.unit * CUT - e.paid / e.n; row(L["Against what you paid"], (g < 0 and "-" or "+") .. exact(math.abs(g)), g < 0 and RED or GREEN) end
      if me.low then local _, h = c:Text(0, y + 2, w, me.low, 12, RED, { wrap = true }); y = y + h + 6 end
      if p == "sell" then word = L("Put up %d at %s", me.n, exact(me.unit)) elseif p == "really" then word = L("Yes, %d at %s all the same", me.n, exact(me.unit)) elseif p == "sure" then word = L["Yes, put it up"] else word, on = L["Putting it up..."], false end
    end
    if me.note then local _, h = c:Text(0, y + 2, w, me.note, 12, "gold", { wrap = true }); y = y + h + 8 end
    y = y + 5
    if now() < lock then on = false end
    local _, b = c:Button(0, y, w, 30, word, on and button or nil, { sel = on and not me.low, dim = not on })
    AU.button = b
    y = y + 36
    local sw = c:Button(0, y, 0, 22, at < #list and L["Skip"] or L["Leave it"], function() if cur == me and not pend then cancel(); go(1) end end, { dim = true })
    local nx = list[at + 1]
    if nx then c:Text(w, y + 5, max(20, w - sw - 10), L("Then: %s", DK.Name(nx.id)), 12, "dim", { right = true }) end
    y = y + 28
    -- (all that comes after it, at a glance)
    local n = #list - at
    if n > 1 then
      local fit = floor((w + 4) / 28)
      for i = 1, min(n, n > fit and fit - 1 or fit) do
        local it = list[at + i]
        local _, ic, q = T.Kit.ItemLook(it.id)
        c:Icon((i - 1) * 28 + 1, y + 1, 22, ic, q)
        c:Card((i - 1) * 28, y, 24, 24, { flat = true, item = it.id })
      end
      if n > fit then c:Text(w, y + 5, 40, "+" .. n - fit + 1, 12, "dim", { right = true }) end
      y = y + 30
    end
  end
  c:Finish(y)
  win:SetHeight(y + 18)
end
function AU.Draw() draw() end

local function todo(asked) local l = {}; for _, j in ipairs(DK.Queue(asked)) do if not passed[j.id] then l[#l + 1] = j end end return l end
-- begin with what there is to do; asked = you pressed the button on the page
local neutral                            -- the goblins' house: another market, with other prices
function AU.Start(asked)
  if not open or not (D:Ready() and D.db) then return end
  if neutral then if asked then Q:Print(L["This is the goblins' auction house, another market: the trading desk is for the one of your side."]) end return end
  if asked then shut, passed = nil, {}; Q.Hub.Cfg().tradeShut = nil end
  if shut then return end
  local docked = showTab()
  if docked and Q.Hub.Cfg().tradeShut then return end
  cancel()
  MK.Ready()
  list, at, cur = todo(asked), 0, nil
  if #list == 0 and not docked then
    if asked then Q:Print(L["Nothing to do here right now."]) end
    if win then win:Hide() end
    return
  end
  if not win then build() end
  -- (shown, but on a window that another addon has hidden: out of there)
  if not win:IsShown() or not win:IsVisible() then win:Show(); put() end
  saw(list)
  if tab then tab.new = 0; dock() end
  if #list == 0 then draw() else go(1) end
end
-- the tab: open, or tucked away; remembered for the next visit
function AU.Toggle()
  if win and win:IsVisible() then AU.Close(true) else AU.Start(true) end
end
function AU.Close(byYou)
  cancel()
  local docked = tab and tab:IsVisible()
  if byYou then if docked then Q.Hub.Cfg().tradeShut = true else shut = true end end
  cur, list, at = nil, {}, 0
  if win then win:Hide() end
  if docked and byYou then tab.new = AU.New(); dock() end
end
local function start()
  if open then return end
  open, shut, passed = true, nil, {}
  local _, id = Q.ParseGUID(Q.UnitGUID("npc"))
  local f = id and D.db and D:Faction(id)
  neutral = type(f) == "string" and f:find("A", 1, true) and f:find("H", 1, true) and true or false
  hooks()
  -- (after the auction house's own window, and what other addons put beside it)
  if not neutral and DK.Auto() then showTab() end
  local function arrive(n)
    noTabYet = false
    if not (open and DK.Auto()) then return end
    -- (tucked away, and its window isn't there yet: a few seconds more, before it's on its own)
    if Q.Hub.Cfg().tradeShut and not neutral and not frame() and n < 10 then noTabYet = true; Q.After(0.5, function() arrive(n + 1) end) return end
    AU.Start()
  end
  Q.After(0.8, function() arrive(0) end)
end
local function stop()
  if not open then return end
  AU.Close()
  open, noTabYet = false, false
  if tab then tab:Hide() end
end
Q:On("AUCTION_HOUSE_SHOW", start)
Q:On("AUCTION_HOUSE_CLOSED", stop)
-- (something was put on the list, or the prices are worked out, while the auction house is open and nothing is being done there)
local function maybe()
  if open and tab and tab:IsShown() and Q.Hub.Cfg().tradeShut then tab.new = AU.New(); dock() return end
  if open and not noTabYet and not shut and not neutral and not cur and not pend and DK.Auto() and #todo() > 0 then Q.Throttle("trade", 0.3, function() if open and not noTabYet and not shut and not cur and not pend then AU.Start() end end) end end
Q:On("QC_MARKET", maybe)
Q:On("QC_DESK", maybe)
Q:On("PLAYER_MONEY", function() if pend and pend.kind ~= "post" or #late > 0 then settle() end; if cur then Q.Throttle("tradegold", 0.3, function() if cur and cur.phase == "buy" then draw() end end) end end)
