-- The buying trip of the profession guide (user 2026-12-25: "make it so they can add more then one thing at once, so if the user presses buy, the
-- other buy buttons should turn into buy this too or this instead"). Only what you click "Buy" for is on it. It knows how many are still to
-- come, picks the vendors - as few stops as possible, the near ones first - and leads the arrow from one to the next.
-- What happens at the vendor: VendorHelp.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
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
  if not (Q.GearGuide and Q.GearGuide.WayTo(s.p, title, not click, "buy")) then return false end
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
  if key == "auction" then return false end        -- (a recipe that is bought in the auction house)
  local c, npc = PG.Vendor(item)
  if not (c and npc) then return false end
  -- (for your own crafting lists: from a vendor when you said so, whatever the auction house has)
  if key ~= "recipe" and key ~= "craft" then local _, how = PG.Price(item); if how ~= "vendor" then return false end end
  local _, p = PG.Seller(item, n)
  return p ~= nil
end
-- what it's for, as a key of its own: the whole way of a profession belongs to that one; with what is said about it
local function reason(key)
  key = tostring(key or "all")
  if key == "all" then return "all:" .. (PG.line or 0), { line = PG.line } end
  if key == "craft" then return key, { craft = true } end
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
-- one step of the way ("8776:65")
local function isStep(k) return k:find("^%d+:%d+$") ~= nil end
-- (a step: on it with exactly what the page shows, for nothing else - user 2026-12-26: "the buy buttons should be only buying the amount needed for
-- that item/step shown")
local function onIt(e, key, n)
  if not isStep(key) then return covered(e, key, n) end
  if e.n ~= n then return false end
  -- (or the whole way needs it for this step alone: the same ones)
  local way = wayOf(key)
  for k, x in pairs(e.keys) do if k ~= key and k ~= way and x.n > 0 then return false end end
  return true
end
-- what comes on the trip for it (what you carry may be another need's already), what others keep on it, and is there any other
local function share(e, k, n)
  if not e or isStep(k) then return n, 0, false end
  local stay, has, other = 0, 0, false
  for x, o in pairs(e.keys) do
    if x == k or k:find("^all:") and wayOf(x) == k then has = has + (o.has or 0) else stay, other = stay + o.n, true end
  end
  return other and max(0, n + PG.Have(e.item) - has) or n, stay, other
end
local function sum(e) local n = 0; for _, w in pairs(e.keys) do n = n + w.n end return n end
-- so many of a thing are on the trip for that need, and so many in all
function BT.Number(item, key)
  local e = BT.Find(item)
  local w = e and e.keys[key]
  return w and w.n or 0, e and e.n or 0
end
-- exactly so many more for that need, whatever else the thing is on the trip for (MyCraft.lua: the number its question named)
function BT.More(item, n, key)
  local e = BT.Find(item)
  if not e then return BT.Add(item, n, key) end
  if n < 1 then return nil end
  local k, w = reason(key)
  if not e.keys[k] then w.n, w.has = 0, 0; e.keys[k] = w end
  e.keys[k].n = e.keys[k].n + n
  Q.char.buyTrip.t = clock()
  e.back, none[item] = nil, nil
  e.n = sum(e)
  e.need = e.n + PG.Have(item)
  changed(true)
end
-- that need got smaller (MyCraft.lua): so many of it stay on the trip at most. Never more than there were
function BT.Trim(item, key, n)
  local e, i = BT.Find(item)
  local w = e and e.keys[key]
  if not w or w.n <= n then return end
  w.n = max(0, n)
  if w.n < 1 then e.keys[key] = nil end
  e.n = sum(e)
  e.need = e.n + PG.Have(item)
  if e.first == key and not e.keys[key] then e.first = needs(e)[1] end
  if e.n < 1 then table.remove(Q.char.buyTrip.list, i) end
  changed()
end
-- n: how many you're short of now; key: what for (a step, "all" = the whole way, "recipe"); only: this instead of what is on it.
-- A step's is all of that thing there is on it then; the whole way's holds its steps', other needs come on top. Returns the vendor and whether the arrow goes there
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
  if isStep(k) and not onIt(e, k, n) then e.keys = {} end
  if not onIt(e, k, n) then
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
-- the whole way's is on it, and nothing else needs that thing: only what one step takes of it stays (a click to look, no way is set, whoever
-- was sold out stays so). Never more than there was. Returns how many there were, nil: left alone
function BT.Lower(item, n, key)
  local e = BT.Find(item)
  local k, w = reason(key)
  local way = isStep(k) and wayOf(k)
  if not e or not way or n < 1 or e.n <= n or not e.keys[way] then return nil end
  for x, o in pairs(e.keys) do if x ~= way and o.n > 0 then return nil end end
  if not BT.Can(item, n, key) then return nil end
  local was, have = e.n, PG.Have(item)
  w.n, w.has = n, have
  e.keys, e.first, e.back = { [k] = w }, k, nil
  e.n, e.need = n, n + have
  changed()
  return was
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
  elseif w.craft then t = L["For your crafting lists"]
  elseif w.line and PG.NAME[w.line] then t = L("For %s", L[PG.NAME[w.line]]) end
  if t and #ks > 1 then t = t .. " " .. L("and %d more", #ks - 1) end
  return t
end

-- the buttons a thing gets: { { text, click, tip, kind = "on" / "strong" / "off" / nil }, ... }; nil: no vendor for it
function BT.Buttons(item, n, key, first)
  local e = BT.Find(item)
  if not e and not BT.Can(item, n, key) then return nil end
  local k = reason(key)
  -- (the auction house has it for less by now: what is on the trip stays as it is)
  if e and (onIt(e, k, n) or not BT.Can(item, n, key)) then
    return { { L["On this trip"], function()
      for _, s in ipairs(BT.stops) do for _, x in ipairs(s.items) do
        if x.item == item then
          if not s.wait then BT.Lead(s) elseif not (Q.Hub and Q.Hub.Say(L["Sold out for now"])) then Q:Print(L["Sold out for now"]) end
        end
      end end
    end, L["Click: lead me there"], kind = "on" },
      { L["Remove"], function() BT.Remove(item) end, L["Takes it off your buying trip"], kind = "off" } }
  end
  -- (another number of it is on the trip, and this takes its place)
  local add, _, other = share(e, k, n)
  if e and (isStep(k) or k:find("^all:") and not other) then
    return { { L("Buy %d", n), function() PG.BuyMat(item, n, key) end, L("On your buying trip: %d. This makes it %d.", e.n, n), kind = "strong" },
      { L["Remove"], function() BT.Remove(item) end, L["Takes it off your buying trip"], kind = "off" } }
  end
  if BT.Active() then
    return { { k == "recipe" and L["Buy this too"] or L("Buy %d", add), function() PG.BuyMat(item, n, key) end, L["Adds it to your buying trip"], kind = "strong" },
      { L["Only this"], function() PG.BuyMat(item, n, key, true) end, L["Drops the rest of the trip and goes for this alone"], kind = "off" } }
  end
  return { { first or L("Buy %d", n), function() PG.BuyMat(item, n, key) end, L["The arrow leads you to the nearest vendor who has it"] } }
end

-- ------------------------------------------------------------------ are you sure?
-- user 2026-12-26: "Add Very Obvious and noticable are you sure confirmation with the amount your buying and how much it is costs". In the middle
-- of the screen, the rest darkened: before something goes on the trip, and at the vendor before the money is spent (VendorHelp.lua).
-- o = { item, n, cost, why, where, note, yes = fn, paid = the money goes now, guess = the cost isn't known for sure }
-- or several things in one question: o.rows = { { head = "From a vendor" } or { item, n, each, cost, guess, note }, ... } and o.yesText
-- red and green whatever the look is (user 2026-12-27: "Change things circled in red to red and blue to green": the head, "It costs" and Cancel
-- red, Yes green)
local sure
local SW = 430
local ROWS, ROW = 11, 34                  -- (lines of a question with several things, how high each is)
local RED, GREEN, INK = { 0.72, 0.13, 0.11 }, { 0.13, 0.50, 0.19 }, { 1, 1, 1 }
local function big(parent, size, color, just)
  local t = T.Text(parent, size, color)
  t:SetJustifyH(just or "LEFT")
  return t
end
local function makeSure()
  sure = CreateFrame("Button", "QuesticusSure", UIParent)
  sure:SetFrameStrata("FULLSCREEN_DIALOG"); sure:SetFrameLevel(200)
  sure:SetAllPoints(UIParent)
  sure:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local dark = sure:CreateTexture(nil, "BACKGROUND"); dark:SetAllPoints(); dark:SetColorTexture(0, 0, 0, 0.62)
  -- (the second click of a double click was meant for what lay here before)
  local function no() if now() >= (sure.ready or 0) then BT.NotSure() end end
  sure:SetScript("OnClick", no)
  local b = CreateFrame("Frame", nil, sure)
  sure.box = b
  b:SetSize(SW, 300); b:SetPoint("CENTER", 0, 60)
  b:EnableMouse(true)
  local halo = b:CreateTexture(nil, "BACKGROUND", nil, -2)
  halo:SetTexture(Q.MEDIA .. "glow"); halo:SetPoint("TOPLEFT", -34, 34); halo:SetPoint("BOTTOMRIGHT", 34, -34)
  b.halo = halo
  T.RFill(b, T.c.bg, 8); T.Border(b, T.c.accent, 8, 2)
  local top = CreateFrame("Frame", nil, b)
  top:SetPoint("TOPLEFT", 8, -8); top:SetPoint("TOPRIGHT", -8, -8); top:SetHeight(40)
  b.top = T.RFill(top, RED, 5)
  b.head = big(top, 21, INK, "CENTER"); b.head:SetPoint("CENTER", 0, 0)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(54, 54); b.icon:SetPoint("TOPLEFT", 20, -62)
  b.name = big(b, 21, T.c.text); b.name:SetPoint("TOPLEFT", 88, -62); b.name:SetWidth(SW - 108); b.name:SetWordWrap(true)
  b.why = big(b, 13, T.c.dim); b.why:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4); b.why:SetWidth(SW - 108); b.why:SetWordWrap(true)
  -- (several things: each on a line of its own, more than fit are scrolled with the wheel)
  b.rows = {}
  b.more = big(b, 12, T.c.accent, "CENTER"); b.more:SetWidth(SW - 40); b.more:SetWordWrap(false)
  b:EnableMouseWheel(true)
  b:SetScript("OnMouseWheel", function(_, d)
    local o = sure.o
    if not (o and o.rows) then return end
    local at = max(0, min(#o.rows - ROWS, (sure.from or 0) - d))
    if at ~= sure.from then sure.from = at; b.List(o) end
  end)
  b.costs = big(b, 16, T.c.bad); b.cost = big(b, 27, T.c.gold, "RIGHT")
  b.have = big(b, 13, T.c.dim); b.purse = big(b, 13, T.c.text, "RIGHT")
  b.left = big(b, 13, T.c.good); b.rest = big(b, 13, T.c.good, "RIGHT")
  for _, f in ipairs({ b.costs, b.cost, b.have, b.purse, b.left, b.rest }) do f:SetWordWrap(false) end
  b.note = big(b, 13, T.c.accent); b.note:SetWidth(SW - 40); b.note:SetWordWrap(true)
  b.where = big(b, 13, T.c.dim); b.where:SetWidth(SW - 40); b.where:SetWordWrap(true)
  b.no = T.Button(b, "Cancel", 110, 42); b.no.label:SetFont(T.FONT, 15, "")
  b.no:SetPoint("BOTTOMRIGHT", -18, 18)
  b.no:SetScript("OnClick", no)
  b.yes = T.Button(b, "", SW - 156, 42); b.yes.label:SetFont(T.FONT, 16, "")
  b.yes:SetPoint("BOTTOMLEFT", 18, 18)
  local function dye(f, c, k)
    f.bg:SetVertexColor(min(1, c[1] * k), min(1, c[2] * k), min(1, c[3] * k), 1)
    f.label:SetTextColor(INK[1], INK[2], INK[3], 1)
    T.SetBorderColor(f, min(1, c[1] * 1.35), min(1, c[2] * 1.35), min(1, c[3] * 1.35), 1)
  end
  b.Paint = function() dye(b.yes, GREEN, 1); dye(b.no, RED, 1) end
  for f, c in pairs({ [b.yes] = GREEN, [b.no] = RED }) do
    f:SetScript("OnEnter", function() dye(f, c, 1.1) end)
    f:SetScript("OnLeave", function() dye(f, c, 1) end)
  end
  b.yes:SetScript("OnClick", function()
    if now() < (sure.ready or 0) then return end
    local fn = sure.o and sure.o.yes
    BT.NotSure()
    if fn then fn() end
  end)
  sure.t = 0
  sure:SetScript("OnUpdate", function(s, el) s.t = s.t + el; b.halo:SetAlpha(0.55 + 0.35 * math.sin(s.t * 4)) end)
  -- (Escape says no to the question alone: the windows under it and the vendor stay open)
  sure:SetScript("OnKeyDown", function(s, key)
    if key ~= "ESCAPE" or InCombatLockdown and InCombatLockdown() then return end
    pcall(s.SetPropagateKeyboardInput, s, false)
    BT.NotSure()
  end)
  sure:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusSure") end
end
-- the lines of several things, from sure.from on; returns how high they are
local function makeRow(b)
  local f = CreateFrame("Frame", nil, b)
  f:SetSize(SW - 40, ROW)
  f.line = f:CreateTexture(nil, "BACKGROUND"); f.line:SetPoint("BOTTOMLEFT"); f.line:SetPoint("BOTTOMRIGHT"); f.line:SetHeight(1); f.line:SetColorTexture(1, 1, 1, 0.08)
  f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(26, 26); f.icon:SetPoint("LEFT", 0, 0)
  f.name = big(f, 14, T.c.text); f.name:SetWordWrap(false)
  f.sub = big(f, 11, T.c.dim); f.sub:SetPoint("BOTTOMLEFT", 34, 3); f.sub:SetPoint("RIGHT", -96, 0); f.sub:SetWordWrap(false)
  f.cost = big(f, 14, T.c.gold, "RIGHT"); f.cost:SetPoint("RIGHT", 0, 0); f.cost:SetWidth(110); f.cost:SetWordWrap(false)
  return f
end
local function listRows(o)
  local b = sure.box
  local n = min(ROWS, #o.rows)
  for i = 1, max(n, #b.rows) do
    local e = i <= n and o.rows[(sure.from or 0) + i]
    local f = b.rows[i]
    if e then
      if not f then f = makeRow(b); b.rows[i] = f end
      f:ClearAllPoints(); f:SetPoint("TOPLEFT", 20, -56 - (i - 1) * ROW)
      f.name:ClearAllPoints()
      f.icon:SetShown(e.head == nil)
      if e.head then
        f.name:SetPoint("BOTTOMLEFT", 0, 6); f.name:SetPoint("RIGHT", 0, 0)
        f.name:SetText(Q.Color(T.HEX.accent, e.head)); f.sub:SetText(""); f.cost:SetText("")
      else
        T.Pic(f.icon, C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.item) or "Interface\\Icons\\INV_Misc_QuestionMark", 26, true)
        local sub = {}
        if e.each then sub[1] = L("%s each", BT.Money(e.each)) end
        if e.note then sub[#sub + 1] = e.note end
        f.name:SetPoint(#sub > 0 and "TOPLEFT" or "LEFT", 34, #sub > 0 and -4 or 0); f.name:SetPoint("RIGHT", -96, 0)
        f.name:SetText(Q.Color(T.HEX.gold, e.n .. " x") .. " " .. D:Name("i" .. e.item))
        f.sub:SetText(table.concat(sub, ". "))
        f.cost:SetText(e.cost and (e.guess and "~" or "") .. BT.Money(e.cost) or "")
      end
      f:Show()
    elseif f then f:Hide() end
  end
  local rest = #o.rows - n
  b.more:SetShown(rest > 0)
  if rest > 0 then b.more:SetText(L("%d lines more: turn the mouse wheel", rest)); b.more:ClearAllPoints(); b.more:SetPoint("TOP", 0, -56 - n * ROW - 4) end
  return n * ROW + (rest > 0 and 20 or 0)
end
function BT.NotSure() if sure then sure.o = nil; sure:Hide() end end
function BT.Asked() return sure and sure:IsShown() and sure.o or nil end
function BT.Sure(o)
  if not sure then makeSure() end
  local b = sure.box
  local function high(f) local h = f:GetStringHeight(); return type(h) == "number" and not Q.Secret(h) and max(14, h) or 14 end
  sure.o, sure.ready, sure.t = o, now() + 0.35, 0
  sure.from = 0
  b.List = listRows
  T.Scale(b, min(1.4, max(1, Q.db.guide.scale or 1)))
  local a = T.c.accent
  b.halo:SetVertexColor(a[1], a[2], a[3], 1)
  b.head:SetText(L["Are you sure?"])
  for _, f in ipairs({ b.icon, b.name, b.why }) do f:SetShown(o.rows == nil) end
  local y
  if o.rows then y = 56 + listRows(o) + 8
  else
    for _, f in ipairs(b.rows) do f:Hide() end
    b.more:Hide()
    T.Pic(b.icon, C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(o.item) or "Interface\\Icons\\INV_Misc_QuestionMark", 54, true)
    b.name:SetText(Q.Color(T.HEX.gold, o.n .. " x") .. " " .. D:Name("i" .. o.item))
    b.why:SetText(o.why or "")
    y = 62 + max(54, high(b.name) + 4 + high(b.why)) + 16
  end
  local function row(l, r, lt, rt, h)
    l:ClearAllPoints(); r:ClearAllPoints()
    l:SetPoint("LEFT", b, "TOPLEFT", 20, -y - h / 2); r:SetPoint("RIGHT", b, "TOPRIGHT", -20, -y - h / 2)
    l:SetText(lt); r:SetText(rt)
    y = y + h
  end
  row(b.costs, b.cost, o.guess and L["It costs about"] or L["It costs"], BT.Money(o.cost), 36)
  local purse = BT.Purse()
  local ok = purse >= o.cost
  row(b.have, b.purse, L["You have"], BT.Money(purse), 20)
  row(b.left, b.rest, ok and L["Enough, left after"] or L["Not enough, missing"], BT.Money(math.abs(purse - o.cost)), 20)
  local tone = ok and T.c.good or T.c.bad
  b.left:SetTextColor(tone[1], tone[2], tone[3]); b.rest:SetTextColor(tone[1], tone[2], tone[3])
  y = y + 6
  for _, e in ipairs({ { b.note, o.note }, { b.where, o.where } }) do
    e[1]:SetShown(e[2] ~= nil)
    if e[2] then e[1]:SetText(e[2]); e[1]:ClearAllPoints(); e[1]:SetPoint("TOPLEFT", 20, -y - 4); y = y + high(e[1]) + 6 end
  end
  b.yes.label:SetText(o.yesText or L("Yes, buy %d for %s", o.n, (o.guess and "~" or "") .. BT.Money(o.cost)))
  for size = 16, 10, -1 do
    b.yes.label:SetFont(T.FONT, size, "")
    local w = b.yes.label:GetStringWidth()
    if type(w) ~= "number" or Q.Secret(w) or w <= SW - 176 then break end
  end
  b.Paint()
  b:SetHeight(y + 14 + 42 + 18)
  -- (many things on a small screen: as big as there is room for)
  local room = UIParent:GetHeight()
  if o.rows and type(room) == "number" and not Q.Secret(room) and room > 0 then
    local s = min(1.4, max(1, Q.db.guide.scale or 1))
    T.Scale(b, max(0.6, min(s, (room - 150) / (y + 74))))
  end
  -- (every other key goes on to the game; in a fight that can't be set, so no key is caught then)
  local free = not (InCombatLockdown and InCombatLockdown()) and sure.SetPropagateKeyboardInput ~= nil
  if free then free = pcall(sure.SetPropagateKeyboardInput, sure, true) end
  sure:EnableKeyboard(free)
  sure:Show()
  if sure.Raise then sure:Raise() end
end
-- before it goes on the trip: what it is, what he takes for it, who has it
function BT.Ask(item, n, key, only, yes)
  local npc, p = PG.Seller(item, n)
  local e = BT.Find(item)
  local k, w = reason(key)
  local place = BT.Place(p)
  local note
  local add = n
  if only and BT.Active() then note = L["Drops the rest of the trip and goes for this alone"]
  elseif e and isStep(k) and e.n ~= n then note = L("Instead of the %d on your buying trip.", e.n)
  elseif e and not isStep(k) and not covered(e, k, n) then
    -- (what this one takes the place of doesn't count)
    local stay, other
    add, stay, other = share(e, k, n)
    if stay > 0 then note = L("On top of the %d on your buying trip.", stay) elseif not other and e.n > 0 and e.n ~= n then note = L("Instead of the %d on your buying trip.", e.n) end
  end
  -- (sold in lots: what you come home with is what is said)
  local v = npc and D.db.vp and D.db.vp[npc] and D.db.vp[npc][item]
  local lot = type(v) == "table" and max(1, v[2] or 1) or 1
  local real = math.ceil(add / lot) * lot
  if real > add then local t = L("You need %d, sold %d at a time.", add, lot); note = note and t .. " " .. note or t end
  -- (something came in while it was asked: asked again with the right number, or there is nothing left to buy. What left your bags was
  -- crafted with: the step needs that much less)
  local have, go = PG.Have(item), yes
  yes = function()
    local d = PG.Have(item) - have
    if d <= 0 then go(n) elseif n - d > 0 then BT.Ask(item, n - d, key, only, go) end
  end
  BT.Sure({ item = item, n = real, cost = npc and BT.Cost(item, add, npc) or (PG.Vendor(item) or 0) * add, why = BT.For({ keys = { [k] = { n = n, spell = w.spell, from = w.from, to = w.to, line = w.line } } }), note = note,
    where = (npc and L("Sold by %s", D:Name("c" .. npc) .. (place and ", " .. place or "")) .. ". " or "") .. L["Nothing is paid yet: the arrow leads you there, and you're asked again before you pay."], yes = yes })
end
-- (a fight begins: out of the way)
Q:On("PLAYER_REGEN_DISABLED", function() BT.NotSure() end)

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
