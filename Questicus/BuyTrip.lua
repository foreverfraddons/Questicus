-- The buying trip of the profession guide (user 2026-12-25: "make it so they can add more then one thing at once, so if the user presses buy, the
-- other buy buttons should turn into buy this too or this instead"). Only what you click "Buy" for is on it. It knows how many are still to
-- come, picks the vendors - as few stops as possible, the near ones first - and leads the arrow from one to the next.
-- What happens at the vendor: VendorHelp.lua.
local Q = Questicus
local L = Q.L
local D, PG = Q.Data, Q.ProfGuide
local BT = {}
Q.BuyTrip = BT
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function now() return GetTime and GetTime() or 0 end
local function clock() return GetServerTime and GetServerTime() or time and time() or 0 end
local KEEP = 86400                       -- a trip from yesterday is over
local LOOKS = 6000                       -- how much it looks at most (a set of stops, a pair of them)
local STOP = 2100                        -- one stop more has to save this much way (yards, some five minutes on foot)

-- { { item, n = still to come, need = asked for in all, keys = { [what it's for] = { n = its share of n, spell, from, to / line,
--     has = the pieces in your bags that are for it } }, first = the one that came first }, ... }
local function list() local t = Q.char and Q.char.buyTrip; return type(t) == "table" and type(t.list) == "table" and t.list or {} end
BT.List = list
function BT.Find(item) for i, e in ipairs(list()) do if e.item == item then return e, i end end end
function BT.Active() return #list() > 0 end

-- "1g 20s 5c", to the copper
function BT.Money(c)
  c = floor((c or 0) + 0.5)
  local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = L("%dg", g) end
  if s > 0 then t[#t + 1] = L("%ds", s) end
  if k > 0 or #t == 0 then t[#t + 1] = L("%dc", k) end
  return table.concat(t, " ")
end
function BT.Purse()
  local m = GetMoney and GetMoney()
  return not Q.Secret(m) and tonumber(m) or 0
end
-- does this item teach something?
local teach
function BT.IsRecipe(item)
  if not D.db then return false end
  if not teach then
    teach = {}
    for spell, r in pairs(D.db and D.db.recipe or {}) do
      for _, it in ipairs(type(r) == "table" and type(r.i) == "table" and r.i or {}) do teach[it] = spell end
    end
  end
  return teach[item] ~= nil
end
-- what this vendor takes for that many, as far as somebody saw it
function BT.Cost(item, n, npc)
  local p = D.db.vp and D.db.vp[npc] and D.db.vp[npc][item]
  if p and (p[1] or 0) > 0 then
    local lot = max(1, p[2] or 1)
    return ceil(n / lot) * p[1]
  end
  return (PG.Vendor(item) or 0) * n
end
function BT.Place(p)
  local m = p and D:MapPos(p)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return info and info.name or nil
end

-- ------------------------------------------------------------------ the stops
-- [item] = { [npc] = true }: seen without it, on this trip
local none = {}
BT.stops = {}
-- a point of theirs, the nearest to `from` as the crow flies
local function spot(npc, from)
  local best, bd
  for _, p in ipairs(D:Points("c" .. npc) or {}) do
    if p.i and p.x and D.Open(p) then
      local d = from and Q.Flight:Rough(from, p) or 0
      if not bd or d < bd then best, bd = p, d end
    end
  end
  return best, bd
end
local function plan()
  local todo, stops, late = {}, {}, {}
  for _, e in ipairs(list()) do if e.n > 0 then todo[#todo + 1] = e end end
  if #todo == 0 then return stops end
  local from = Q.Planner.From()
  -- who sells what
  local sells, npcs, open = {}, {}, {}
  for i, e in ipairs(todo) do
    local lots, few = PG.Sellers(e.item, e.n, none[e.item])
    local l = #lots > 0 and lots or few
    local any
    for _, npc in ipairs(l) do
      if spot(npc) then
        any = true
        if not sells[npc] then sells[npc] = {}; npcs[#npcs + 1] = npc end
        sells[npc][i] = true
      end
    end
    if not any and not none[e.item] then
      -- (only somebody you have to do something for first)
      local who = PG.Seller(e.item, e.n)
      if who and spot(who) then any = true; if not sells[who] then sells[who] = {}; npcs[#npcs + 1] = who end; sells[who][i] = true end
    end
    if any then open[#open + 1] = i else late[#late + 1] = e end
  end
  local function nearest(keys, at)
    local p, k = Q.Planner.NearestOf(keys, D.Open, at)
    return k and tonumber(k:sub(2)), p
  end
  if #open > 0 then
    -- those who sell the same things are one group; of each only those near you, or near somebody you may have to go to anyway
    local groups, order = {}, {}
    for _, npc in ipairs(npcs) do
      local t = {}
      for _, i in ipairs(open) do if sells[npc][i] then t[#t + 1] = i end end
      local id = table.concat(t, ",")
      if not groups[id] then groups[id] = { has = t }; order[#order + 1] = groups[id] end
      table.insert(groups[id], npc)
    end
    local cand, seen = {}, {}
    local function closest(g, at)
      local best, bp, bd
      for _, npc in ipairs(g) do
        local p, d = spot(npc, at)
        if p and (not bd or d < bd) then best, bp, bd = npc, p, d end
      end
      if best and not seen[best] then seen[best] = true; cand[#cand + 1] = { npc = best, p = bp, has = g.has } end
      return bp
    end
    local anchors = {}
    for _, g in ipairs(order) do anchors[#anchors + 1] = closest(g, from) end
    if #open > 1 and #order > 1 then
      for a = 1, min(#anchors, 12) do for _, g in ipairs(order) do closest(g, anchors[a]) end end
    end
    -- how long a round is: always on to the nearest one left
    local far, looks = {}, 0
    local function between(a, b)
      local t = far[a or 0]
      if not t then t = {}; far[a or 0] = t end
      local d = t[b]
      if not d then
        local p = a and a.p or not a and from
        d = p and Q.Flight:Rough(p, b.p) or 0
        t[b] = d
      end
      return d
    end
    local function round(set)
      local left, at, way, out = {}, nil, 0, {}
      for k, c in ipairs(set) do left[k] = c end
      looks = looks + #left * #left / 2
      while #left > 0 do
        local b, bd
        for k, c in ipairs(left) do local d = between(at, c); if not bd or d < bd then b, bd = k, d end end
        way = way + bd
        out[#out + 1] = table.remove(left, b)
        at = out[#out]
      end
      return way, out
    end
    -- (those with the most of it first: a good answer early ends the search early; the thing the fewest of them sell comes first)
    table.sort(cand, function(a, b) if #a.has ~= #b.has then return #a.has > #b.has end return a.npc < b.npc end)
    local who = {}
    for _, i in ipairs(open) do who[i] = {} end
    for _, c in ipairs(cand) do for _, h in ipairs(c.has) do table.insert(who[h], c) end end
    local first = {}
    for k, i in ipairs(open) do first[k] = i end
    table.sort(first, function(a, b) if #who[a] ~= #who[b] then return #who[a] < #who[b] end return a < b end)
    local best, bestCost
    local set, got = {}, {}
    local function go(k)
      looks = looks + 1
      -- (long lists: the best found by then will do)
      if bestCost and (#set * STOP >= bestCost or looks > LOOKS) then return end
      while first[k] and (got[first[k]] or 0) > 0 do k = k + 1 end
      if not first[k] then
        local way, out = round(set)
        local cost = way + #set * STOP
        if not bestCost or cost < bestCost then best, bestCost = out, cost end
        return
      end
      for _, c in ipairs(who[first[k]]) do
        set[#set + 1] = c
        for _, h in ipairs(c.has) do got[h] = (got[h] or 0) + 1 end
        go(k + 1)
        for _, h in ipairs(c.has) do got[h] = got[h] - 1 end
        set[#set] = nil
        if looks > LOOKS then return end
      end
    end
    go(1)
    -- each thing at the first stop that has it; the vendor himself: of all who sell what you get there the one who is the quickest to reach
    local taken, at = {}, from
    for _, c in ipairs(best or {}) do
      local s = { items = {} }
      local idx = {}
      for _, i in ipairs(c.has) do if not taken[i] then taken[i] = true; idx[#idx + 1] = i; s.items[#s.items + 1] = todo[i] end end
      if #idx > 0 then
        local keys = {}
        for _, npc in ipairs(npcs) do
          local all = true
          for _, i in ipairs(idx) do if not sells[npc][i] then all = false end end
          if all then keys[#keys + 1] = "c" .. npc end
        end
        s.npc, s.p = nearest(keys, at)
        if not s.npc then s.npc, s.p = c.npc, c.p end
        at = s.p
        stops[#stops + 1] = s
      end
    end
  end
  -- everybody who has it is sold out: said, not led to
  for _, e in ipairs(late) do
    local who, p = PG.Seller(e.item, e.n)
    stops[#stops + 1] = { npc = who, p = p, items = { e }, wait = true }
  end
  for _, s in ipairs(stops) do
    s.cost = 0
    for _, e in ipairs(s.items) do s.cost = s.cost + (s.npc and BT.Cost(e.item, e.n, s.npc) or 0) end
  end
  return stops
end
function BT.Total() local c = 0; for _, s in ipairs(BT.stops) do if not s.wait then c = c + (s.cost or 0) end end return c end

-- ------------------------------------------------------------------ the arrow
-- what it was last sent to by the trip: { npc, title }
local way
local function ours() local c = Q.Way and Q.Way.cur; return way ~= nil and type(c) == "table" and c.title == way.title end
-- click: you asked for it - also when the arrow leads to a waypoint of yours now; on: also when it was there once and is gone
local function lead(click, stop, on)
  local s = stop
  if not s then for _, x in ipairs(BT.stops) do if not x.wait then s = x break end end end
  if not s or not s.p or not s.npc then
    if ours() then Q.Way.Next() end
    way = nil
    return false
  end
  local name = D:Name("c" .. s.npc)
  local e = s.items[1]
  local title = #s.items == 1 and L("%s: buy %d %s", name, e.n, D:Name("i" .. e.item)) or L("%s: buy %d things", name, #s.items)
  if not click then
    -- (standing in front of him already)
    if BT.at == s.npc then return false end
    if Q.Way and Q.Way.cur and not ours() then return false end
    -- (it leads there already, or you cleared it: not set again by itself)
    if way and way.npc == s.npc and (way.title == title and ours() or not on and not (Q.Way and Q.Way.cur)) then return false end
  end
  if not (Q.GearGuide and Q.GearGuide.WayTo(s.p, title)) then return false end
  way = { npc = s.npc, title = title }
  return true
end
function BT.Lead(stop) return lead(true, stop) end
-- you leave a vendor: on to the next stop (not back to the one you just left)
-- was: he was a stop of it when you came
function BT.Left(npc, was)
  for _, s in ipairs(BT.stops) do
    if not s.wait then if s.npc ~= npc then lead(false, nil, was) end return end
  end
end
-- where the arrow goes, in words
function BT.Where()
  local a, b
  for _, s in ipairs(BT.stops) do if not s.wait and s.npc then if not a then a = s elseif not b then b = s end end end
  if not a then return nil end
  if b then return L("The arrow leads you to %s, then to %s.", D:Name("c" .. a.npc), D:Name("c" .. b.npc)) end
  local e = a.items[1]
  if #a.items == 1 then return L("The arrow leads you to %s: buy %d %s", D:Name("c" .. a.npc), e.n, D:Name("i" .. e.item)) end
  return L("The arrow leads you to %s.", D:Name("c" .. a.npc))
end

-- ------------------------------------------------------------------ on it, off it
local function changed(click)
  if not BT.Active() then
    if Q.char then Q.char.buyTrip = nil end
    wipe(none); BT.stops = {}
  elseif D:Ready() and D.db then BT.stops = plan() end
  local ok = lead(click)
  if Q.Send then Q:Send("QC_TRIP") end
  return ok
end
BT.Changed = changed
-- a vendor sells it, and it's him the guide would send you to (recipes: always)
function BT.Can(item, n, key)
  local c, npc = PG.Vendor(item)
  if not (c and npc) then return false end
  if key ~= "recipe" then local _, how = PG.Price(item); if how ~= "vendor" then return false end end
  local _, p = PG.Seller(item, n)
  return p ~= nil
end
-- what it's for, as a key of its own: the whole way of a profession belongs to that one; with what is said about it
local function reason(key)
  key = tostring(key or "all")
  if key == "all" then return "all:" .. (PG.line or 0), { line = PG.line } end
  local spell, to = key:match("^(%d+):(%d+)$")
  if spell then
    spell, to = tonumber(spell), tonumber(to)
    local from
    for _, s in ipairs(PG.route and PG.route.steps or {}) do if s.spell == spell and s.to == to then from = s.from end end
    return key, { spell = spell, from = from, to = to }
  end
  return key, key ~= "recipe" and { line = PG.line } or {}
end
-- the whole way a step is part of
local function wayOf(key)
  local spell = tonumber(key:match("^(%d+):%d+$"))
  local r = spell and D.db and D.db.recipe and D.db.recipe[spell]
  return type(r) == "table" and r.s and "all:" .. r.s or nil
end
-- the needs of one, the first one first
local function needs(e)
  local ks = {}
  for k in pairs(e.keys) do ks[#ks + 1] = k end
  table.sort(ks, function(a, b) if (a == e.first) ~= (b == e.first) then return a == e.first end return a < b end)
  return ks
end
-- is that need on the trip, with as many as you're short of now? (n doesn't know that some in your bags are for another need)
local function covered(e, key, n)
  local k = e.keys[key] and key or wayOf(key)
  local w = k and e.keys[k]
  if not w then return false end
  return w.n + (w.has or 0) >= n + PG.Have(e.item)
end
local function sum(e) local n = 0; for _, w in pairs(e.keys) do n = n + w.n end return n end
-- n: how many you're short of now; key: what for (a step, "all" = the whole way, "recipe"); only: this instead of what is on it.
-- Another need comes on top, the whole way's holds its steps'. Returns the vendor and whether the arrow goes there
function BT.Add(item, n, key, only)
  if not Q.char or (n or 0) < 1 then return nil end
  local k, w = reason(key)
  if only then Q.char.buyTrip = nil; wipe(none) end
  local t = Q.char.buyTrip
  if type(t) ~= "table" or type(t.list) ~= "table" then t = { list = {} }; Q.char.buyTrip = t end
  t.t = clock()
  local e = BT.Find(item)
  local have = PG.Have(item)
  if not e then
    e = { item = item, n = 0, keys = {}, last = have }
    t.list[#t.list + 1] = e
  end
  if not covered(e, k, n) then
    -- (in place of what it was, or of its steps: they are part of it)
    local has, was = 0, false
    for _, x in ipairs(needs(e)) do
      if x == k or k:find("^all:") and wayOf(x) == k then has, was = has + (e.keys[x].has or 0), was or x == e.first; e.keys[x] = nil end
    end
    if next(e.keys) == nil then e.first, has = k, have elseif was then e.first = k end
    w.has = has
    w.n = max(0, n + have - has)
    e.keys[k] = w
    -- (worked out from what you have now: what you just sold is in it)
    e.back = nil
    e.n = sum(e)
    e.need = e.n + have
  end
  none[item] = nil
  local ok = changed(true)
  local who
  for _, s in ipairs(BT.stops) do for _, x in ipairs(s.items) do if x == e then who = s.npc end end end
  return who, ok
end
function BT.Remove(item)
  local _, i = BT.Find(item)
  if not i then return end
  table.remove(Q.char.buyTrip.list, i)
  none[item] = nil
  changed()
end
function BT.Cancel()
  if Q.char then Q.char.buyTrip = nil end
  changed()
end
-- this one has none of it (any more): the next one who does
function BT.SoldOut(item, npc)
  if not (npc and BT.Find(item)) or none[item] and none[item][npc] then return end
  none[item] = none[item] or {}
  none[item][npc] = true
  changed()
end
-- in words, what one is for
function BT.For(e)
  local ks = {}
  for k, w in pairs(e.keys) do if w.n > 0 then ks[#ks + 1] = k end end
  -- (a whole way first)
  table.sort(ks, function(a, b) local x, y = a:find("^all:") ~= nil, b:find("^all:") ~= nil; if x ~= y then return x end return a < b end)
  local w = e.keys[ks[1]]
  if not w then return nil end
  local t
  if w.spell and D.db and D.db.recipe and D.db.recipe[w.spell] then
    local name = PG.RecipeName(w.spell, D.db.recipe[w.spell])
    t = w.from and L("For %s, skill %d to %d", name, w.from, w.to) or L("For %s", name)
  elseif w.line and PG.NAME[w.line] then t = L("For %s", L[PG.NAME[w.line]]) end
  if t and #ks > 1 then t = t .. " " .. L("and %d more", #ks - 1) end
  return t
end

-- the buttons a thing gets: { { text, click, tip, kind = "on" / "strong" / "off" / nil }, ... }; nil: no vendor for it
function BT.Buttons(item, n, key, first)
  local e = BT.Find(item)
  if not e and not BT.Can(item, n, key) then return nil end
  if e and covered(e, (reason(key)), n) then
    return { { L["On this trip"], function()
      for _, s in ipairs(BT.stops) do for _, x in ipairs(s.items) do
        if x.item == item then
          if not s.wait then BT.Lead(s) elseif not (Q.Hub and Q.Hub.Say(L["Sold out for now"])) then Q:Print(L["Sold out for now"]) end
        end
      end end
    end, L["Click: lead me there"], kind = "on" },
      { L["Remove"], function() BT.Remove(item) end, L["Takes it off your buying trip"], kind = "off" } }
  end
  if BT.Active() then
    return { { L["Buy this too"], function() PG.BuyMat(item, n, key) end, L["Adds it to your buying trip"], kind = "strong" },
      { L["Only this"], function() PG.BuyMat(item, n, key, true) end, L["Drops the rest of the trip and goes for this alone"], kind = "off" } }
  end
  return { { first or L["Buy"], function() PG.BuyMat(item, n, key) end, L["The arrow leads you to the nearest vendor who has it"] } }
end

-- ------------------------------------------------------------------ what arrives
-- (a loading screen: the bags fill up again, that's nothing you bought; what you had before it is compared once they're there)
local quiet = 0
function BT.Count()
  if not BT.Active() or now() < quiet then return end
  local gone, moved
  local l = list()
  for i = #l, 1, -1 do
    local e = l[i]
    local have = PG.Have(e.item)
    -- (sold by mistake and bought back at the vendor: that's not a new one)
    if e.last and have < e.last and BT.at then e.back = (e.back or 0) + e.last - have end
    local got = e.last and have - e.last or 0
    -- (used, sold, sent away: the first need's go first)
    if got < 0 then
      local d = -got
      for _, k in ipairs(needs(e)) do local w = e.keys[k]; local x = min(d, w.has or 0); w.has, d = (w.has or 0) - x, d - x end
    end
    if got > 0 and (e.back or 0) > 0 then
      local b = min(got, e.back)
      e.back, got = e.back - b, got - b
      local w = e.keys[needs(e)[1] or 0]
      if w then w.has = (w.has or 0) + b end
    end
    if not BT.at then e.back = nil end
    if got > 0 then
      e.n = e.n - got
      local rest = got
      for _, k in ipairs(needs(e)) do
        local w = e.keys[k]
        local take = min(rest, w.n)
        w.n, w.has, rest = w.n - take, (w.has or 0) + take, rest - take
      end
      moved = true
      if Q.Send then Q:Send("QC_GOT", e.item, got) end
      if e.n <= 0 then
        table.remove(l, i); gone = true
        if Q.Send then Q:Send("QC_BOUGHT", e.item) end
      end
    end
    e.last = have
  end
  if gone and #l == 0 then Q:Print(L["You have everything of your buying trip."]) end
  if gone or moved then changed() end
end
Q:On("BAG_UPDATE_DELAYED", BT.Count)
Q:On("PLAYER_ENTERING_WORLD", function()
  quiet = now() + 4
  Q.After(4.1, BT.Count)
end)
-- a recipe you learned some other way is no longer wanted
Q:On("NEW_RECIPE_LEARNED", function(spell)
  if Q.Secret(spell) or not BT.Active() then return end
  local r = D.db and D.db.recipe and D.db.recipe[spell]
  for _, it in ipairs(type(r) == "table" and type(r.i) == "table" and r.i or {}) do BT.Remove(it) end
end)
-- back in the game: the trip goes on
Q:On("QC_READY", function()
  local t = Q.char and Q.char.buyTrip
  if type(t) == "table" and type(t.list) == "table" then
    for i = #t.list, 1, -1 do
      local e = t.list[i]
      if type(e) == "table" and type(e.item) == "number" and type(e.n) == "number" and type(e.keys) == "table" then
        e.last, e.back = nil, nil
        for k, w in pairs(e.keys) do if type(w) ~= "table" or type(w.n) ~= "number" then e.keys[k] = nil end end
        if next(e.keys) == nil then table.remove(t.list, i) end
      else table.remove(t.list, i) end
    end
  end
  if t and (type(t) ~= "table" or type(t.t) ~= "number" or clock() - t.t > KEEP or not BT.Active()) then Q.char.buyTrip = nil end
  Q.After(5, function() if BT.Active() and #BT.stops == 0 and D:Ready() and D.db then changed() end end)
end)
local function look()
  if Q.Hub and Q.Hub.Shown and Q.Hub.Shown("prof") then Q.Hub.Soon(0.1) end
  Q.Throttle("proflist", 0.1, PG.Refresh)
end
Q:On("QC_TRIP", look)
Q:On("PLAYER_MONEY", function() if BT.Active() then look() end end)
