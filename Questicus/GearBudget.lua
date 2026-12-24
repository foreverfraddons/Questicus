-- What you want to spend at the auction house on gear (user 2026-12-23: "Add a price limit per item and a total budget input to filter items
-- according to those limits from auctionhouse when suggesting items, and add a sort option to sort from best to cheapest"): the most for one
-- item, the most for all of them together, and the lists by price. Kept per character; nothing is left out before prices are known.
local Q = Questicus
local L = Q.L
local GG, GV, PG = Q.GearGuide, Q.GearLevel, Q.ProfGuide
local floor, min, max = math.floor, math.min, math.max
local B = {}
Q.GearBudget = B

local function num(k) local v = Q.char and tonumber(Q.char[k]); return v and v > 0 and v or nil end
function B.Max() return num("gearMax") end
function B.Total() return num("gearBudget") end
-- the most a single item may cost: a piece over the whole budget can't be bought either
function B.Cap() local a, b = B.Max(), B.Total(); return a and b and min(a, b) or a or b end
-- are there prices to go by? (EyeKneed's scan, or Auctionator once it knows what something common costs: linen, wool, silk, runecloth,
-- copper ore, peacebloom, light leather)
local COMMON = { 2589, 2592, 4306, 14047, 2770, 2447, 2318 }
local seen, seenAt = false, -10
function B.Ready()
  if GG.Scanned() then return true end
  local A = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  if not (A and A.GetAuctionPriceByItemID) then return false end
  local t = GetTime and GetTime() or 0
  if not seen and t - seenAt > 5 then
    seenAt = t
    for _, id in ipairs(COMMON) do
      local ok, p = pcall(A.GetAuctionPriceByItemID, "Questicus", id)
      if ok and type(p) == "number" and p > 0 then seen = true; break end
    end
  end
  return seen
end
-- do the limits count now? (B.Free: worked out as if there were none - how ready for raids you are doesn't depend on your purse)
local free = false
function B.On() return not free and B.Cap() ~= nil and B.Ready() end
function B.Free(fn, ...)
  if free then return fn(...) end
  free = true
  local function back(ok, ...)
    free = false
    if not ok then error((...), 0) end
    return ...
  end
  return back(pcall(fn, ...))
end
function B.Set(which, copper)
  Q.char[which] = copper and copper > 0 and copper or nil
  GG.Stale()
end
-- "5" and "5g" are gold, "2g 50s", "80s", "1.5"; nil: nothing typed (no limit), false: can't be read
function B.Parse(text)
  local t = tostring(text or ""):lower():gsub("%s+", ""):gsub(",", ".")
  if t == "" then return nil end
  -- (1.000 and 1,000,000 are thousands; "5." is 5)
  if t:find("^%d%d?%d?%.%d%d%d") then t = t:gsub("%.(%d%d%d)%f[%D]", "%1") end
  t = t:gsub("^(%d+)%.$", "%1")
  local n = t:match("^%d*%.?%d+$")
  if n then t = n .. "g" end
  local sum, any = 0, false
  local rest = t:gsub("(%d*%.?%d+)([gsc])", function(v, u)
    any = true
    sum = sum + tonumber(v) * (u == "g" and 10000 or u == "s" and 100 or 1)
    return ""
  end)
  if not any or rest ~= "" then return false end
  sum = floor(sum + 0.5)
  if sum <= 0 then return nil end
  return min(sum, 99999999999)
end
function B.Text(c)
  if not c then return "" end
  local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = g .. "g" end
  if s > 0 then t[#t + 1] = s .. "s" end
  if k > 0 then t[#t + 1] = k .. "c" end
  return table.concat(t, " ")
end

-- ------------------------------------------------------------------ the lists by level
-- an auction house option within your limits? What you have already always is
function B.Fits(x)
  local cap = B.Cap()
  if not B.On() or x.worn or GV.Own(x) then return true end
  if x.suffix then
    local up, looked = GV.OnSale(x.id)
    if looked then
      for _, p in pairs(up) do if p <= cap then return true end end
      return false
    end
  end
  local p = GG.OnSale(x.id)
  -- (nobody knows its price: not for sale when the house was read as a whole, else it may be)
  if not p then return not GG.Scanned() end
  return p <= cap
end
-- what an option costs you there and what it gains then (with a random enchantment: of the best one you can buy); price nil: not known
function B.Cost(x)
  if x.kind ~= "a" or GV.Own(x) then return 0, x.gain end
  if x.suffix then
    local o = GV.BestOnSale(x)
    if o then return o.price, x.gain - max(0, x.score - o.score) end
  end
  return GG.OnSale(x.id), x.gain
end
-- "best" or "cheap"
function B.Sorting() return Q.char.gearSort == "cheap" and "cheap" or "best" end
function B.Turn() Q.char.gearSort = B.Sorting() == "best" and "cheap" or nil end
-- a list (best first) by price when you want that: upgrades first, the cheapest on top, as good as before where it costs the same; a price
-- nobody knows goes last. cost(entry) -> copper or nil, gain
function B.Sort(list, cost)
  if B.Sorting() ~= "cheap" then return list end
  local key = {}
  for i, x in ipairs(list) do
    local p, g = cost(x)
    key[x] = { (g == nil or g == true or type(g) == "number" and g > 0.05) and 0 or 1, p or math.huge, i }
  end
  table.sort(list, function(a, b)
    local x, z = key[a], key[b]
    for i = 1, 3 do if x[i] ~= z[i] then return x[i] < z[i] end end
    return false
  end)
  return list
end

-- ------------------------------------------------------------------ the best pieces for the whole budget
-- only what is better than everything cheaper is worth a look: by cost, each one gaining more than the one before
local function front(l)
  table.sort(l, function(a, b) if a.cost ~= b.cost then return a.cost < b.cost end return a.val > b.val end)
  local out, top = {}, 0
  for _, e in ipairs(l) do if e.val > top + 1e-9 then out[#out + 1] = e; top = e.val end end
  return out
end
local function pairsOf(a, b)
  local out = {}
  for _, x in ipairs(a) do out[#out + 1] = { cost = x.cost, val = x.val, x.x } end
  if a ~= b then for _, z in ipairs(b) do out[#out + 1] = { cost = z.cost, val = z.val, z.x } end end
  for i, x in ipairs(a) do
    for j, z in ipairs(b) do
      if (a ~= b or j > i) and x.x.id ~= z.x.id then out[#out + 1] = { cost = x.cost + z.cost, val = x.val + z.val, x.x, z.x } end
    end
  end
  return out
end
local MANY = { finger = true, trinket = true }
local STEPS = 300
-- got = { [slot] = options, each with .pull (its gain, weighed) }; returns the options to take, what they cost
function B.Pick(got, total)
  local groups = {}
  -- (the best and the cheapest dozen of a slot are enough to choose from)
  local function entries(slot)
    local l = {}
    for _, x in ipairs(got[slot] or {}) do
      local cost, gain = B.Cost(x)
      if cost and cost <= total and gain > 0.05 then l[#l + 1] = { cost = cost, val = x.pull * gain / x.gain, x = x } end
    end
    table.sort(l, function(a, b) if a.val ~= b.val then return a.val > b.val end return a.cost < b.cost end)
    local out, least = {}, math.huge
    for i, e in ipairs(l) do if i <= 12 or e.cost < least then out[#out + 1] = e end; least = min(least, e.cost) end
    return out
  end
  for _, s in ipairs(GG.SLOTS) do
    if s ~= "relic" and s ~= "onehand" and s ~= "offhand" and s ~= "twohand" and got[s] then
      local e = entries(s)
      local o = {}
      if MANY[s] then o = pairsOf(e, e) else for _, x in ipairs(e) do o[#o + 1] = { cost = x.cost, val = x.val, x.x } end end
      groups[#groups + 1] = front(o)
    end
  end
  -- (the hands are one choice: a two-hander, or something in each)
  local hands = pairsOf(entries("onehand"), entries("offhand"))
  for _, x in ipairs(entries("twohand")) do hands[#hands + 1] = { cost = x.cost, val = x.val, x.x } end
  groups[#groups + 1] = front(hands)
  local states = { { cost = 0, val = 0 } }
  for _, g in ipairs(groups) do
    if #g > 0 then
      local by = {}
      local function put(cost, val, from, e)
        local k = floor(cost * STEPS / total)
        local o = by[k]
        if not o or val > o.val + 1e-9 or val > o.val - 1e-9 and cost < o.cost then by[k] = { cost = cost, val = val, from = from, e = e } end
      end
      for _, s in ipairs(states) do
        put(s.cost, s.val, s.from, s.e)
        for _, e in ipairs(g) do if s.cost + e.cost <= total then put(s.cost + e.cost, s.val + e.val, s, e) end end
      end
      local l = {}
      for _, s in pairs(by) do l[#l + 1] = s end
      table.sort(l, function(a, b) if a.cost ~= b.cost then return a.cost < b.cost end return a.val > b.val end)
      states = {}
      local top = -1
      for _, s in ipairs(l) do if s.val > top + 1e-9 then states[#states + 1] = s; top = s.val end end
    end
  end
  local out, s = {}, states[#states]
  local spent = s.cost
  while s and s.e do for _, x in ipairs(s.e) do out[#out + 1] = x end; s = s.from end
  return out, spent
end

-- ------------------------------------------------------------------ the lists for 60
-- can it only be bought at the auction house? (a craft that isn't yours to make; found all over the world)
local function bought(id)
  local r = GG.Item(id)
  local any = false
  for _, s in ipairs(r and r.src or {}) do
    if s[1] == "c" and not s.own and GG.CraftOf(s).state == "none" or s[1] == "d" and (s[2] or 0) == 0 and (s[3] or 0) == 0 then any = true else return false end
  end
  return any
end
-- what it costs you: 0 when you can get it otherwise, nil: not known
function B.CostID(id)
  if Q.Gear.IsWornID(id) or GG.Have(id) or not bought(id) then return 0 end
  return GG.OnSale(id)
end
function B.TooDear(id)
  local cap = B.Cap()
  if not B.On() then return false end
  local p = B.CostID(id)
  if not p then return GG.Scanned() end
  return p > cap
end
-- not to be suggested: a craft you can't get, or over what you want to spend
function GG.Skip(id) return GG.OwnCraft(id) and true or B.TooDear(id) end
-- your biggest upgrades, best first, as long as the money lasts
function B.Spend(list, most)
  local total = B.On() and B.Total()
  local left, spent, out = total, 0, {}
  for _, x in ipairs(list) do
    if #out >= most then break end
    local p = total and B.CostID(x.id) or 0
    if p and (not total or p <= left) then
      out[#out + 1] = x
      if total then left = left - p; spent = spent + p end
    end
  end
  return out, total and spent or nil
end
-- a planned outfit over the budget: the piece to give up, the one that gains least for its money. nil: within the budget
function B.Over(plan)
  local total = B.On() and B.Total()
  if not total then return nil end
  local sum, worst, wr = 0, nil, nil
  for inv, id in pairs(plan.at) do
    local p = B.CostID(id) or 0
    if p > 0 then
      sum = sum + p
      local ok, loss = pcall(plan.loss, inv, (GG.WornAt(inv)))
      local r = (ok and tonumber(loss) or 0) / p
      if not worst or r < wr or r == wr and id < worst then worst, wr = id, r end
    end
  end
  plan.spent = sum
  if sum > total then return worst end
end
-- part of the key of what is kept: other limits, another plan
function B.Key() return B.On() and tostring(B.Max()) .. "/" .. tostring(B.Total()) .. "/" .. GG.looks or "" end
function B.DearText(n)
  if n == 1 then return L["1 auction house item isn't shown: over your price limit or not for sale."] end
  return L("%d auction house items aren't shown: over your price limit or not for sale.", n)
end
