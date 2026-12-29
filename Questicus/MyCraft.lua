-- "Workbench": the Professions page the other way round - you pick what to make, Questicus helps (user 2026-12-27: "a normal crafting page that
-- assists players in the same way but under their control not our guides"). One list per profession (2026-12-28: "Seperate lists for each one but you
-- can build them all at once, and you can craft all lists or just one list"). Here: the lists, what they take, how each thing is got, what the next
-- click makes. Drawn by HubCraft.lua.
--   Q.char.craftLists = { [profession] = { { s = recipe's spell, n = how many }, ... } }
--   Q.char.craftWay = { [item] = "make" | "vendor" | "ah" | "farm" }: how you want to get it, when you said so
--   Q.char.craftGet = { [profession] = true }: whose things were put on the buying trip and the shopping list; craftAh = { [item] = { how many of it are ours, how many were on it before } }
local Q = Questicus
local L = Q.L
local D, QS, PG, BT, PW = Q.Data, Q.Quests, Q.ProfGuide, Q.BuyTrip, Q.ProfWheel
local MC = {}
Q.MyCraft = MC
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
MC.MOST = 999
-- the ones that make things
local MAKES = { [171] = true, [164] = true, [165] = true, [197] = true, [202] = true, [333] = true, [185] = true, [129] = true, [186] = true }

-- ------------------------------------------------------------------ the lists
local function rec(spell) local r = D.db and D.db.recipe and D.db.recipe[spell]; return type(r) == "table" and r or nil end
MC.Rec = rec
-- yours: { { profession, skill, cap }, ... }, { [profession] = skill }
function MC.Lines()
  local out, mine, have = {}, PG.Mine()
  for _, p in ipairs(mine) do if MAKES[p[1]] then out[#out + 1] = p end end
  return out, have
end
local cleaned
local function store()
  local c = Q.char
  if cleaned ~= c.craftLists or type(c.craftLists) ~= "table" then
    -- (saved by an older version, or damaged: only what makes sense)
    local t = {}
    for line, l in pairs(type(c.craftLists) == "table" and c.craftLists or {}) do
      if MAKES[line] and type(l) == "table" then
        t[line] = {}
        for _, e in ipairs(l) do
          local r = type(e) == "table" and type(e.s) == "number" and rec(e.s)
          if r and r.s == line and type(e.n) == "number" and e.n >= 1 then table.insert(t[line], { s = e.s, n = min(MC.MOST, floor(e.n)) }) end
        end
      end
    end
    c.craftLists = t
    cleaned = t
    if type(c.craftWay) ~= "table" then c.craftWay = {} end
    if type(c.craftGet) ~= "table" then c.craftGet = {} end
    if type(c.craftAh) ~= "table" then c.craftAh = {} end
  end
  return c.craftLists
end
function MC.List(line) return store()[line] or {} end
function MC.Find(spell) local r = rec(spell); for i, e in ipairs(r and MC.List(r.s) or {}) do if e.s == spell then return e, i end end end
local function look(sec) if Q.Hub and Q.Hub.Soon and Q.Hub.Shown("prof") then Q.Hub.Soon(sec or 0.05) end end
-- so many of it on its profession's list; 0: off it
function MC.Set(spell, n)
  local r = rec(spell)
  if not r or not MAKES[r.s] then return end
  local s = store()
  s[r.s] = s[r.s] or {}
  local e, i = MC.Find(spell)
  n = min(MC.MOST, max(0, floor(n or 0)))
  if n < 1 then if i then table.remove(s[r.s], i) end
  elseif e then e.n = n else table.insert(s[r.s], { s = spell, n = n }) end
  MC.Later()
  Q:Send("QC_CRAFTLIST")
  look()
end
function MC.Add(spell, n) local e = MC.Find(spell); MC.Set(spell, (e and e.n or 0) + n) end
function MC.Clear(line) store()[line] = nil; MC.Later(); Q:Send("QC_CRAFTLIST"); look() end
-- the entries of those professions, one after the other: { { s, n, line }, ... }
function MC.Flat(lines)
  local out = {}
  for _, l in ipairs(lines) do for _, e in ipairs(MC.List(l)) do out[#out + 1] = { s = e.s, n = e.n, line = l } end end
  return out
end

-- ------------------------------------------------------------------ how a thing is got
-- (once in so many days: made only when you say so, never by itself)
local SLOW = { [14342] = true, [15407] = true, [12360] = true }
-- the recipe of yours that makes it: with the profession that needs it, else with another one of yours; spell, profession
function MC.Maker(item, line, have)
  if not have then have = select(2, PG.Mine()) end
  local function try(l)
    local mk = l and have[l] and PG.Maker(l, item)
    if mk and PG.Known(mk) then return mk end
  end
  local mk = try(line)
  if mk then return mk, line end
  for _, l in ipairs({ 186, 197, 165, 164, 202, 333, 171, 185, 129 }) do
    if l ~= line then mk = try(l); if mk then return mk, l end end
  end
end
function MC.Ways(item, line, have)
  local out = {}
  if MC.Maker(item, line, have) then out[1] = "make" end
  if PG.Vendor(item) and select(2, PG.Seller(item, 1)) then out[#out + 1] = "vendor" end
  out[#out + 1] = "ah"
  if PG.FarmFor(item, 1) then out[#out + 1] = "farm" end
  return out
end
-- (what you said, as long as it still goes; else: made when it's a part, from a vendor when he's the cheaper one, else the auction house)
function MC.Way(item, line, have)
  store()
  local ways = MC.Ways(item, line, have)
  local said = Q.char.craftWay[item]
  for _, w in ipairs(ways) do if w == said then return w, ways end end
  local _, l = MC.Maker(item, line, have)
  if l and l ~= 171 and not SLOW[item] then return "make", ways end
  local _, how = PG.Price(item)
  for _, w in ipairs(ways) do if w == "vendor" and how == "vendor" then return w, ways end end
  return "ah", ways
end
-- the next way of getting it; nil: there is only one
function MC.Turn(item, line)
  local w, ways = MC.Way(item, line)
  if #ways < 2 then return nil end
  for i, x in ipairs(ways) do if x == w then w = ways[i % #ways + 1] break end end
  Q.char.craftWay[item] = w
  MC.Forget()
  MC.Later()
  look()
  return w
end
-- copper for one that way; is it only a guess?
function MC.Price(item, way)
  if way == "farm" or way == "make" then return 0, false end
  if way == "vendor" then return PG.Vendor(item) or 0, false end
  local p = PG.OnSale(item)
  if p then return p, false end
  local v, how = PG.Price(item)
  return v or 0, how ~= "auction"
end

-- ------------------------------------------------------------------ what it all takes
-- entries = { { s, n, line }, ... }, in this order: what you own is used once, a part you make yourself is broken down to what goes into it.
-- count = how many of an item you have (your bags and bank; PG.InBags = the bags alone). Returns { miss = { [item] = n }, make = { [item] = n },
-- use = { [item] = n }, ready = { [entry] = true / false }, line = { [item] = the profession that needs it } }
-- inBags = how many of an item the bags alone hold (they are used up first): what comes out of the bank is noted then, too:
-- bank = { [item] = { n, by = { { number of the entry, how many for it }, ... } } }
function MC.Plan(entries, count, inBags)
  count = count or PG.Have
  local _, have = PG.Mine()
  local own, p = {}, { miss = {}, make = {}, use = {}, ready = {}, line = {} }
  local path, short = {}, false
  local ways = {}
  local stock, near, at = {}, {}, 0
  if inBags then p.bank = {} end
  local function want(item, n, line)
    p.use[item] = (p.use[item] or 0) + n
    p.line[item] = p.line[item] or line
    if own[item] == nil then own[item] = count(item); stock[item] = own[item]; if inBags then near[item] = min(own[item], inBags(item)) end end
    local k = min(own[item], n)
    -- (what is over from a recipe that makes several was never in the bank)
    if inBags and k > 0 then
      local s = min(k, stock[item])
      local b = min(s, near[item])
      stock[item], near[item] = stock[item] - s, near[item] - b
      s = s - b
      if s > 0 then
        local e = p.bank[item] or { n = 0, by = {} }
        p.bank[item] = e
        e.n = e.n + s
        local l = e.by[#e.by]
        if l and l[1] == at then l[2] = l[2] + s else e.by[#e.by + 1] = { at, s } end
      end
    end
    own[item], n = own[item] - k, n - k
    if n <= 0 then return end
    if ways[item] == nil then ways[item] = MC.Way(item, line, have) end
    local mk, ml
    if ways[item] == "make" and not path[item] then mk, ml = MC.Maker(item, line, have) end
    if not mk then p.miss[item] = (p.miss[item] or 0) + n; short = true return end
    local y = max(1, PG.Yield(mk))
    local c = ceil(n / y)
    own[item] = own[item] + c * y - n
    p.make[item] = (p.make[item] or 0) + c * y
    path[item] = true
    for it, q in pairs(rec(mk).re or {}) do want(it, q * c, ml) end
    path[item] = nil
  end
  for i, e in ipairs(entries) do
    short, at = false, i
    local r = rec(e.s)
    for it, q in pairs(r and type(r.re) == "table" and r.re or {}) do want(it, q * e.n, e.line or r.s) end
    p.ready[i] = not short and r ~= nil and type(r.re) == "table" and next(r.re) ~= nil
  end
  return p
end
-- how many of a recipe your bags hold everything for, parts made first
local cans, cansAt = {}, nil
function MC.Can(spell)
  if cansAt ~= PG.knownAt then cans, cansAt = {}, PG.knownAt end
  local v = cans[spell]
  if v then return v end
  local function ok(n) return MC.Plan({ { s = spell, n = n } }, PG.InBags).ready[1] end
  local lo, hi = 0, 1
  while hi <= 256 and ok(hi) do lo, hi = hi, hi * 2 end
  while hi - lo > 1 do local m = floor((lo + hi) / 2); if ok(m) then lo = m else hi = m end end
  cans[spell] = lo
  return lo
end
function MC.Forget() wipe(cans) end
-- what the materials of one cost, everything bought; is some of it only a guess?
function MC.Cost(spell)
  local p = MC.Plan({ { s = spell, n = 1 } }, function() return 0 end)
  local c, guess = 0, false
  for item, n in pairs(p.miss) do
    local w = MC.Way(item, p.line[item])
    if w == "farm" then w = "ah" end
    local v, g = MC.Price(item, w)
    c, guess = c + v * n, guess or g
  end
  return c, guess
end

-- ------------------------------------------------------------------ what the next click makes
local function keyOf(line, spell) return "my:" .. line .. ":" .. spell end
-- the button for so many of a recipe (ProfCraft.lua's kinds). A part you make yourself comes first, whichever of your professions makes it, and a
-- part's part before that; one you'd rather buy is never made
function MC.State(spell, n, have, key, path)
  local r = rec(spell)
  if not r or not C_TradeSkillUI or not C_TradeSkillUI.CraftRecipe then return nil end
  local run = PG.Running and PG.Running()
  if run and run.key ~= nil and run.key == key then return { kind = "run", n = run.left, spell = run.spell } end
  path = path or {}
  path[spell] = true
  local items, short = {}, nil
  for item in pairs(type(r.re) == "table" and r.re or {}) do items[#items + 1] = item end
  table.sort(items)
  local out
  for _, item in ipairs(items) do
    local c = r.re[item]
    local miss = c * n - PG.InBags(item)
    if miss > 0 and not out and MC.Way(item, r.s, have) == "make" then
      local mk = MC.Maker(item, r.s, have)
      if mk and not path[mk] then
        local s = MC.State(mk, ceil(miss / max(1, PG.Yield(mk))), have, key, path)
        if s and s.kind ~= "short" then if s.kind == "craft" then s.kind, s.item = "part", item end out = s end
      end
    end
    if PG.InBags(item) < c then short = short or { item, c - PG.InBags(item) } end
  end
  path[spell] = nil
  if out then return out end
  if short then return { kind = "short", n = n, spell = spell, short = short } end
  return PG.CraftState(spell, r.s, n, have, { key = key })
end
-- of those lists: { state, s = the entry's recipe, n }; nil: nothing can be made now. 2nd: why not - "empty", "learn", "bank", "miss"
function MC.Next(lines)
  local all = MC.Flat(lines)
  if #all == 0 then return nil, "empty" end
  local _, have = PG.Mine()
  -- (one of ours runs: that one)
  local run = PG.Running and PG.Running()
  if run and type(run.key) == "string" and run.key:find("^my:") then
    local spell = tonumber(run.key:match("(%d+)$"))
    for _, e in ipairs(all) do if e.s == spell then return { state = { kind = "run", n = run.left, spell = run.spell }, s = spell, n = e.n } end end
  end
  -- (in the order of the lists, and never with what an entry before it still waits for)
  local p = MC.Plan(all, PG.InBags)
  local learn = 0
  for i, e in ipairs(all) do
    if not PG.Known(e.s) then
      -- (it comes with the profession, whose window was never open: that first, then its recipes are known)
      if p.ready[i] and PW.Kind(e.s, rec(e.s)) == "given" then return { state = { kind = "open", line = e.line, spell = e.s, n = e.n, read = true }, s = e.s, n = e.n } end
      learn = learn + 1
    elseif p.ready[i] then
      local s = MC.State(e.s, e.n, have, keyOf(e.line, e.s))
      if s and s.kind ~= "short" then return { state = s, s = e.s, n = e.n } end
    end
  end
  if learn == #all then return nil, "learn" end
  local b = MC.Plan(all)
  for i, e in ipairs(all) do if PG.Known(e.s) and b.ready[i] and not p.ready[i] then return nil, "bank" end end
  return nil, "miss"
end
function MC.Craft(lines)
  local x, why = MC.Next(lines)
  if not x then return why end
  PG.Craft(x.state, function() local y = MC.Next(lines); return y and y.state end)
end
-- one was made (ours, or in the game's own window): one less to do. Not a part made for something else
Q:On("QC_CRAFTED", function(spell, key)
  if type(key) == "string" and (key:find("^my:") or key:find("^one:")) and tonumber(key:match("(%d+)$")) ~= spell then return end
  local e = Q.char and D.db and MC.Find(spell)
  if e then MC.Set(spell, e.n - 1) end
end)

-- ------------------------------------------------------------------ getting it
-- what is to be bought and farmed for those lists, and isn't on its way yet:
-- { { item, n = that many more, way, on = on the trip / the list already, cost, guess, npc, lot }, ... }, most costly first in each way
function MC.Orders(lines, only)
  store()
  -- (whose things are on their way already count too: what you own is theirs as well)
  local want, seen = {}, {}
  for _, l in ipairs(lines) do want[#want + 1] = l; seen[l] = true end
  for l in pairs(Q.char.craftGet) do if not seen[l] and #MC.List(l) > 0 then want[#want + 1] = l end end
  local p = MC.Plan(MC.Flat(want))
  -- (no more than those lists are short of by themselves: another list that grew is asked for on its own)
  local own = MC.Plan(MC.Flat(lines)).miss
  local out, sum, guess = {}, 0, false
  for item, n in pairs(p.miss) do
    local way = own[item] and MC.Way(item, p.line[item])
    if way and (not only or only == way) then
      local o = { item = item, way = way, need = n, line = p.line[item], on = 0 }
      if way == "vendor" then
        local ours, all = BT.Number(item, "craft")
        o.n, o.on = min(own[item], n - ours), all
        local npc = PG.Seller(item, max(1, o.n))
        o.npc = npc
        local v = npc and D.db.vp and D.db.vp[npc] and D.db.vp[npc][item]
        o.lot = type(v) == "table" and max(1, v[2] or 1) or 1
        -- (sold so many at a time: what is on the trip already may leave some of a pack over)
        o.get = max(0, ceil((all + max(0, o.n)) / o.lot) - ceil(all / o.lot)) * o.lot
        o.cost = o.n > 0 and (npc and BT.Cost(item, all + o.n, npc) - BT.Cost(item, all, npc) or (PG.Vendor(item) or 0) * o.n) or 0
        if o.get < 1 then o.get, o.cost = o.n, 0 end
      elseif way == "ah" then
        o.on = Q.Hub.OnList(item) or 0
        o.n = min(own[item], n - o.on)
        o.get = o.n
        local v, g = MC.Price(item, "ah")
        o.cost, o.guess = v * max(0, o.n), g
      else o.n, o.get, o.cost = own[item], own[item], 0 end
      if o.n > 0 then out[#out + 1] = o; sum = sum + o.cost; guess = guess or o.guess and true or false end
    end
  end
  local rank = { vendor = 1, ah = 2, farm = 3, make = 4 }
  table.sort(out, function(a, b)
    if a.way ~= b.way then return rank[a.way] < rank[b.way] end
    if a.cost ~= b.cost then return a.cost > b.cost end
    return a.item < b.item
  end)
  return out, sum, guess
end
local function shop() local E = _G.EyeKneed; return type(E) == "table" and type(E.Shop) == "table" and E.Shop.Add and E.Shop or nil end
-- on EyeKneed's list: so many still to buy in all
local function list(item, left)
  local S = shop()
  if not S then return false end
  local ok, e = pcall(S.Find or function() end, item)
  e = ok and type(e) == "table" and e or nil
  if e and not S.SetWant then return false end
  if e then
    if left < 1 and S.Remove and (tonumber(e.got) or 0) < 1 then return (pcall(S.Remove, item)) end
    return (pcall(S.SetWant, item, max(1, (tonumber(e.got) or 0) + left)))
  end
  return left > 0 and (pcall(S.Add, item, left, true)) or false
end
local function name(item) return D:Name("i" .. item) end
-- what of an item on EyeKneed's list is ours, and what was there without us (yours, or the guide's). What was bought or taken off by hand since
-- counts as ours, so nobody else's is ever taken away
local function ours(item, left)
  local a = Q.char.craftAh[item]
  if type(a) ~= "table" or type(a[1]) ~= "number" or type(a[2]) ~= "number" then return 0, left end
  local n, other = a[1], a[2]
  if left >= n + other then return n, left - n end
  return max(0, left - other), min(left, other)
end
local off = {}                         -- { [item] = so many of our share were ticked off, not trimmed or taken away }
-- the list changed (bought, taken off, somebody else's put on it): our share as it is now, before anybody adds to it. Trims nothing
function MC.Seen()
  if not (Q.char and D.db) then return end
  local back, up = PG.WatchBought()
  store()
  for item in pairs(off) do if Q.Hub.OnList(item) == nil then off[item] = nil end end
  local items = {}
  for item in pairs(Q.char.craftAh) do items[#items + 1] = item end
  for _, item in ipairs(items) do
    local a = Q.char.craftAh[item]
    local n, other = ours(item, type(item) == "number" and Q.Hub.OnList(item) or 0)
    if type(a) == "table" and type(a[1]) == "number" and a[1] > n and up and up[item] then off[item] = (off[item] or 0) + a[1] - n end
    Q.char.craftAh[item] = n > 0 and { n, other } or nil
  end
  -- (a tick taken back: what it took off our share is ours again)
  for item, k in pairs(back or {}) do
    local x = min(k, off[item] or 0)
    off[item] = nil
    if x > 0 then
      local a, left = Q.char.craftAh[item], Q.Hub.OnList(item) or 0
      local n = min(left, (a and a[1] or 0) + x)
      Q.char.craftAh[item] = n > 0 and { n, left - n } or nil
    end
  end
end
Q:On("QC_READY", function()
  local E = _G.EyeKneed
  if type(E) == "table" and E.On and shop() then pcall(E.On, E, "IN_SHOP_CHANGED", MC.Seen) end
  MC.Seen()
end)
-- "Get it": the question with every single thing, how many, from where and what it costs; nothing happens without a yes. Returns a word when there's nothing to ask
function MC.Get(lines, only)
  local orders, sum, guess = MC.Orders(lines, only)
  if #orders == 0 then return next(MC.Plan(MC.Flat(lines)).miss) and "on" or "all" end
  local bad
  for _, o in ipairs(orders) do if o.way == "ah" and not shop() then bad = true end end
  if bad then
    for i = #orders, 1, -1 do if orders[i].way == "ah" then sum = sum - orders[i].cost; table.remove(orders, i) end end
    if #orders == 0 then return "noek" end
    guess = false
  end
  local farm = _G.EyeKneed and _G.EyeKneed.Farm and _G.EyeKneed.Farm.Add
  local rows, buys, mail = {}, 0, {}
  local head
  for _, o in ipairs(orders) do
    if head ~= o.way then
      head = o.way
      rows[#rows + 1] = { head = L[({ vendor = "From a vendor", ah = "Auction house", farm = "Farm" })[o.way]] }
    end
    local note
    if o.way == "vendor" and o.get > o.n then note = L("You need %d, sold %d at a time.", o.n, o.lot)
    elseif o.on > 0 then note = o.way == "vendor" and L("On top of the %d on your buying trip.", o.on) or L("On top of the %d on the shopping list.", o.on)
    elseif PG.Have(o.item) > 0 then note = L("You have %d.", PG.Have(o.item)) end
    local m = o.way == "ah" and PG.InMail(o.item)
    if m then mail[#mail + 1] = m .. " x " .. name(o.item) end
    if o.way ~= "farm" then buys = buys + 1 end
    rows[#rows + 1] = { item = o.item, n = o.get, cost = o.way ~= "farm" and o.cost or nil, guess = o.guess, note = note,
      each = o.way ~= "farm" and o.get > 1 and o.cost / o.get or nil }
  end
  local function go()
    -- (worked out anew: something may have come, or been used, while the question stood there)
    local now, cost = MC.Orders(lines, only)
    local was, fresh = {}, 0
    for _, o in ipairs(orders) do was[o.item .. o.way] = o.get end
    for _, o in ipairs(now) do if not (o.way == "ah" and bad) and (was[o.item .. o.way] or 0) < o.get then fresh = fresh + 1 end end
    if fresh > 0 then MC.Get(lines, only) return end
    for _, l in ipairs(lines) do if #MC.List(l) > 0 then Q.char.craftGet[l] = true end end
    local before = Q.Hub.ListNow and Q.Hub.ListNow()
    local ah, far, led = 0, 0, false
    for _, o in ipairs(now) do
      if o.way == "vendor" then BT.More(o.item, o.n, "craft"); led = true
      elseif o.way == "ah" and not bad then 
        MC.Seen()
        local n, other = ours(o.item, o.on)
        if list(o.item, o.on + o.n) then ah = ah + 1; Q.char.craftAh[o.item], off[o.item] = { n + o.n, other }, nil end
      elseif o.way == "farm" and farm then for _, e in ipairs(PG.FarmFor(o.item, o.n, o.line) or {}) do if PG.Farm(e[1], e[2]) then far = far + 1 end end end
    end
    if ah > 0 and Q.Hub.ShowList then Q.Hub.ShowList(before) end
    if far > 0 and _G.EyeKneed.Farm.Open then pcall(_G.EyeKneed.Farm.Open) end
    local t = led and BT.Where()
    if t and Q.Hub.Say then Q.Hub.Say(t) end
    look()
  end
  -- (only farming: no money, no question)
  if buys == 0 then go() return end
  local notes = {}
  if bad then notes[1] = L["What comes from the auction house is left out: EyeKneed isn't loaded, it keeps the shopping list."] end
  if #mail > 0 then notes[#notes + 1] = L("Bought already, look in your mailbox first: %s.", table.concat(mail, ", ")) end
  if guess then notes[#notes + 1] = L["~ is a guess: no auction price seen yet."] end
  BT.Sure({ rows = rows, cost = sum, guess = guess, yes = go, yesText = buys == 1 and L["Yes, get it"] or L["Yes, get all of it"],
    note = #notes > 0 and table.concat(notes, " ") or nil,
    where = L["Nothing is paid yet. At the vendor and in the auction house you see every price again before you pay."] })
end
-- the lists got shorter, or you want a thing another way: what was put on the trip and the shopping list for them goes down with it - never up,
-- that takes another click. So nobody buys what isn't needed any more
function MC.Sync()
  if not (Q.char and D:Ready() and D.db) then return end
  store()
  local get = Q.char.craftGet
  if not next(get) then return end
  local lines = {}
  for l in pairs(get) do if #MC.List(l) > 0 then lines[#lines + 1] = l else get[l] = nil end end
  table.sort(lines)
  local p = MC.Plan(MC.Flat(lines))
  local function need(item, way) return p.miss[item] and MC.Way(item, p.line[item]) == way and p.miss[item] or 0 end
  local trip = {}
  for _, e in ipairs(BT.List()) do if e.keys.craft then trip[#trip + 1] = e.item end end
  for _, item in ipairs(trip) do BT.Trim(item, "craft", need(item, "vendor")) end
  MC.Seen()
  -- (ticked off, and no longer needed: if the tick is taken back it is the player's own)
  for item, k in pairs(off) do local n = min(k, need(item, "ah")); off[item] = n > 0 and n or nil end
  local ah = {}
  for item, a in pairs(Q.char.craftAh) do ah[item] = a end
  for item, a in pairs(ah) do
    local left, other = Q.Hub.OnList(item) or 0, a[2]
    local to = min(left, max(other, need(item, "ah")))
    if to < left then list(item, to); Q.char.craftAh[item] = to > other and { to - other, other } or nil end
  end
  look()
end
-- (some seconds later: the bags tell of what a craft used up a moment after the craft itself)
function MC.Later() Q.Throttle("mycraft", 2.5, MC.Sync) end
-- (the trip called off: nothing of it comes back with the next one)
Q:On("QC_TRIP", function() if Q.char and type(Q.char.craftGet) == "table" and not BT.Active() and not next(type(Q.char.craftAh) == "table" and Q.char.craftAh or {}) then wipe(Q.char.craftGet) end end)

-- ------------------------------------------------------------------ the recipes, yours and the ones you're missing
-- how one is come by, in a word: "trainer", "vendor", "rep", "quest", "drop", "auction", "none"
MC.KINDS = { "trainer", "vendor", "auction", "quest", "rep", "drop", "none" }
local books, booksAt = {}, nil
-- of a profession: { mine = { spells }, miss = { [kind] = { spells } }, n, nmiss }, by the skill they take
function MC.Book(line)
  local at = tostring(PG.knownAt or 0) .. ":" .. tostring(Q.player and Q.player.faction) .. ":" .. tostring(D.db) .. ":" .. tostring(PG.freshAt or 0)
  if booksAt ~= at then books, booksAt = {}, at end
  local b = books[line]
  if b then return b end
  b = { mine = {}, miss = {}, n = 0, nmiss = 0 }
  for spell, r in pairs(D.db.recipe or {}) do
    if type(r) == "table" and r.s == line and type(r.re) == "table" and next(r.re) then
      if PG.Known(spell) then b.mine[#b.mine + 1] = spell; b.n = b.n + 1
      else
        local kind = PW.Kind(spell, r)
        -- (one nobody has a source for, and the game's own tables don't list it either: not in this game)
        if kind == "none" and not (D.db.sla and D.db.sla[spell]) then kind = nil end
        local nm = kind and PG.RecipeName(spell, r) or ""
        if nm:find("NYI") or nm:find("DEPRECATED") or nm:find("^%[?TEST") then kind = nil end
        -- (one that comes with the profession, and its window was never opened: yours, as far as anybody can tell)
        if kind == "given" then b.mine[#b.mine + 1] = spell; b.n = b.n + 1
        elseif kind then b.miss[kind] = b.miss[kind] or {}; table.insert(b.miss[kind], spell); b.nmiss = b.nmiss + 1 end
      end
    end
  end
  local skill = {}
  local function sk(s) local v = skill[s]; if not v then v = PG.SkillAt(s, rec(s)); skill[s] = v end return v end
  table.sort(b.mine, function(x, y) if sk(x) ~= sk(y) then return sk(x) > sk(y) end return x < y end)
  for _, l in pairs(b.miss) do table.sort(l, function(x, y) if sk(x) ~= sk(y) then return sk(x) < sk(y) end return x < y end) end
  books[line] = b
  return b
end
function MC.Stale() books = {} end
Q:On("BAG_UPDATE_DELAYED", function() MC.Forget(); look(0.3) end)
Q:On("SKILL_LINES_CHANGED", function() MC.Forget(); look(0.3) end)
Q:On("PLAYER_MONEY", function() if Q.Hub and Q.Hub.Shown and Q.Hub.Shown("prof") then look(0.3) end end)
