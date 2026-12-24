-- What a class quest chain asks for that you can buy, farm or have made before you start (user 2026-12-24: "if a class quest requires materials or
-- items throughout any of its chain that can be aquired via farming or on auction disclaim them and show them required as prep before doing it
-- if possible route them to thier options to getting them, so it can be done smoother"). The class page shows it over the chain (HubPages3.lua),
-- the guide on the step that starts one.
local Q = Questicus
local L = Q.L
local D, QS, AT, GG, PG = Q.Data, Q.Quests, Q.Attune, Q.GearGuide, Q.ProfGuide
local max, min = math.max, math.min
local CN = {}
Q.ClassNeeds = CN

-- [quest] = "item:how many ...", g = gold the giver takes. Things you find on the way (quest items, bound ones) aren't in it; of the dungeon
-- sets the game itself says which pieces are bound.
-- Generated: audit/prep/gen.lua from ForeverDB and ForeverDB_Full (bonding, the quest's own text). The numbers of 1712: the parchment's.
CN.LIST = {
  [1644] = "2589:10", [1648] = "2589:10", [1712] = "3357:8 4479:8 4480:8 4481:8", [1796] = "5770:1", [1838] = "3575:10", [1921] = "2589:10",
  [1948] = "1529:1", [1961] = "2589:10", [2609] = "3372:1 3421:1 4371:1", [4781] = "3577:1", [6123] = "2449:5", [6128] = "2449:5",
  [7626] = "9264:10", [7627] = "11370:25 14344:6", [7628] = "15416:35", [7630] = "12360:3", [7634] = "18704:1",
  [7642] = "8836:10 12360:6 14047:40 g:150", [7645] = "13724:20 g:50", [7646] = "12800:1 18335:1", [7667] = "12800:1 18335:1", [8256] = "7972:1",
  [8410] = "7067:1 7068:1 7069:1 7070:1", [8411] = "7067:1 7068:1 7069:1 7070:1", [8419] = "14256:1", [8420] = "14256:1", [8905] = "16714:1 g:20",
  [8906] = "16681:1 g:20", [8907] = "16683:1 g:20", [8908] = "16722:1 g:20", [8909] = "16697:1 g:20", [8910] = "16710:1 g:20",
  [8911] = "16703:1 g:20", [8912] = "16735:1 g:20", [8913] = "16714:1 g:20", [8914] = "16681:1 g:20", [8915] = "16683:1 g:20",
  [8916] = "16697:1 g:20", [8917] = "16710:1 g:20", [8918] = "16671:1 g:20", [8919] = "16703:1 g:20", [8920] = "16735:1 g:20",
  [8926] = "16716:1 16717:1", [8927] = "16716:1 16717:1", [8931] = "16676:1 16680:1", [8932] = "16684:1 16685:1", [8933] = "16723:1 16724:1",
  [8934] = "16692:1 16696:1", [8935] = "16712:1 16713:1", [8936] = "16702:1 16705:1", [8937] = "16736:1 16737:1", [8938] = "16676:1 16680:1",
  [8939] = "16684:1 16685:1", [8940] = "16692:1 16696:1", [8941] = "16712:1 16713:1", [8942] = "16672:1 16673:1", [8943] = "16702:1 16705:1",
  [8944] = "16736:1 16737:1", [8951] = "16715:1 16718:1 16719:1", [8952] = "16675:1 16678:1 16679:1", [8953] = "16682:1 16687:1 16689:1",
  [8954] = "16725:1 16728:1 16729:1", [8955] = "16691:1 16694:1 16695:1", [8956] = "16708:1 16709:1 16711:1", [8957] = "16668:1 16669:1 16670:1",
  [8958] = "16699:1 16701:1 16704:1", [8959] = "16732:1 16733:1 16734:1", [8999] = "16706:1 16720:1", [9000] = "16674:1 16677:1",
  [9001] = "16686:1 16688:1", [9002] = "16726:1 16727:1", [9003] = "16690:1 16693:1", [9004] = "16707:1 16721:1", [9005] = "16698:1 16700:1",
  [9006] = "16730:1 16731:1", [9007] = "16706:1 16720:1", [9008] = "16674:1 16677:1", [9009] = "16690:1 16693:1", [9010] = "16707:1 16721:1",
  [9011] = "16666:1 16667:1", [9012] = "16698:1 16700:1", [9013] = "16730:1 16731:1", [9014] = "16686:1 16688:1",
  [9016] = "16715:1 16718:1 16719:1", [9017] = "16675:1 16678:1 16679:1", [9018] = "16682:1 16687:1 16689:1", [9019] = "16691:1 16694:1 16695:1",
  [9020] = "16708:1 16709:1 16711:1", [9021] = "16699:1 16701:1 16704:1", [9022] = "16732:1 16733:1 16734:1", [94434] = "2589:10",
  [97168] = "12800:1 18335:1", [97179] = "8836:10 12360:6 14047:40 g:150", [97184] = "12800:1 18335:1", [97186] = "13724:20 g:50",
}
-- in your bags and your bank (bags: only there)
local function count(item, bagsOnly)
  local f = C_Item and C_Item.GetItemCount or GetItemCount
  if not f then return 0 end
  local ok, n = pcall(f, item, not bagsOnly)
  return ok and type(n) == "number" and not Q.Secret(n) and n or 0
end
CN.Count = count
-- how many your quest log says, once you're on it
local function asks(quest, item, n)
  local e = QS.log[quest]
  local name = Q.GetItemInfo(item) or D:Name("i" .. item)
  for _, o in ipairs(e and e.objectives or {}) do
    local t = type(o.text) == "string" and not Q.Secret(o.text) and o.text:lower()
    local need = o.numRequired
    if t and name and t:find(name:lower(), 1, true) and type(need) == "number" and not Q.Secret(need) and need > 0 then return need end
  end
  return n
end
-- are two quests two ways to the same step?
local function either(a, b)
  for _, x in ipairs((D:QuestExtra(a) or {})[5] or {}) do if x == b then return true end end
  for _, x in ipairs((D:QuestExtra(b) or {})[5] or {}) do if x == a then return true end end
  return false
end
-- what the open quests of a chain ask for: { { item, need, have, quests = { ids }, left }, ... } in the chain's order, copper to have with you
function CN.Of(rows)
  local out, by, gold = {}, {}, 0
  for r, row in ipairs(rows or {}) do
    for _, n in ipairs(row) do
      local s = n.kind == "quest" and n.state ~= "done" and CN.LIST[n.id]
      if s then
        gold = gold + (tonumber(s:match("g:(%d+)")) or 0) * 10000
        for it, c in s:gmatch("(%d+):(%d+)") do
          it = tonumber(it); c = asks(n.id, it, tonumber(c))
          local x = by[it]
          if not x then x = { item = it, need = 0, quests = {}, parts = {} }; by[it] = x; out[#out + 1] = x end
          -- (two quests of which you do one: the bigger number, not both)
          local part
          for _, p in ipairs(x.parts) do if either(p.id, n.id) or p.row == r and p.n == c then part = p end end
          if part then part.n = max(part.n, c) else x.parts[#x.parts + 1] = { id = n.id, row = r, n = c }; x.quests[#x.quests + 1] = n.id end
        end
      end
    end
  end
  for _, x in ipairs(out) do
    for _, p in ipairs(x.parts) do x.need = x.need + p.n end
    x.have = count(x.item)
    x.bank = max(0, x.have - count(x.item, true))
    x.left = max(0, x.need - x.have)
  end
  return out, gold
end
-- the recipe that makes it, one of your own profession first: spell, its line, is it yours
function CN.Recipe(item)
  local have = QS.Skills and QS.Skills() or {}
  local best, line, mine
  for sp, r in pairs(D.db.recipe or {}) do
    if type(r) == "table" and r.m == item and type(r.re) == "table" then
      local yours = r.s and have[r.s] and true or false
      if not best or yours and not mine or yours == mine and sp < best then best, line, mine = sp, r.s, yours end
    end
  end
  return best, line, mine or false
end

-- ------------------------------------------------------------------ where to get it
local function placeOf(p)
  local m = D:MapPos(p)
  local i = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return i and type(i.name) == "string" and i.name or nil
end
-- the nearest spot of somebody out in the world, and how far; how many spots
local function nearest(key)
  local here, best, bd, n = D:PlayerPos(), nil, nil, 0
  for _, p in ipairs(D:Points(key) or {}) do
    if (p.i == 0 or p.i == 1) and not p.dungeon then
      n = n + 1
      -- (another continent: far away)
      local d = here and (here.i == p.i and D.Dist(here, p) or 50000) or 0
      if not bd or d < bd then best, bd = p, d end
    end
  end
  return best, bd, n
end
local function lead(key) local p = nearest(key); return p ~= nil and GG.WayTo(p, D:Name(key)) or false end
-- somebody of a dungeon: its area (a boss who has to be called has no spot, but the dungeon's list has him)
local bossAt
local function dungeonOf(key)
  for _, p in ipairs(D:Points(key) or {}) do if p.dungeon and D:Dungeon(p.dungeon) then return p.dungeon end end
  if not bossAt then
    bossAt = {}
    for _, e in ipairs(Q.Dungeons:List()) do for _, b in ipairs(Q.Bosses:List(e)) do if b.nid and not bossAt[b.nid] then bossAt[b.nid] = e.area end end end
  end
  return key:sub(1, 1) == "c" and bossAt[tonumber(key:sub(2))] or nil
end
-- (a town's guards take your reputation, whatever they carry)
local GUARD = { "Bruiser$", "Guard$", "Guardian$", "Sentry$", "Sentinel$", "Defender$", "Peacekeeper$", "Watchman$", "Enforcer$", "Elite$" }
local function guards(key)
  if D:Faction(tonumber(key:sub(2))) == nil then return false end
  local e = D:EName(key) or ""
  for _, g in ipairs(GUARD) do if e:find(g) then return true end end
  return false
end
local BOXES = { "Chest", "Box", "Crate", "Barrel", "Cache", "Supplies", "Strongbox", "Footlocker", "Coffer", "Lockbox", "Sack", "Bag" }
local function boxed(key)
  local e = key:sub(1, 1) == "o" and D:EName(key) or ""
  for _, b in ipairs(BOXES) do if e:find(b) then return true end end
  return false
end
-- a drop rate as text; "every time" of a mob is one lucky kill, not a rate
local function rate(c) return c and c > 0 and c < 0.995 and " (" .. Q.Bosses.Percent(c) .. ")" or "" end
-- the ways to an item as a menu: { { text, tip, fn }, ... }. n = how many you still need
function CN.Ways(item, n)
  local out = {}
  local function add(text, tip, fn) out[#out + 1] = { text, tip, fn } end
  local name = GG.Name(item)
  local function shop(fn, mats) local before = Q.Hub.ListNow and Q.Hub.ListNow(); if fn() and Q.Hub.Shown() then Q.Hub.ShowList(before, mats or item, name) end Q.Hub.Soon() end
  -- the auction house
  if GG.Sellable(item) and _G.EyeKneed then
    local p = GG.OnSale(item)
    add(p and L("Auction house: about %s", PG.Coin(p * n)) or L["Auction house"], GG.Scanned() and not p and L["None was for sale at the last scan. Puts it on EyeKneed's shopping list"] or L["Puts it on EyeKneed's shopping list"],
      function() shop(function() return GG.Shopping(item, n) end) end)
  end
  -- somebody who sells it
  local vend, mobs, nodes = nil, {}, {}
  local foe = Q.player.faction == "A" and "H" or "A"
  local lv = Q.player.level or 1
  for _, s in ipairs(D:ItemSources(item)) do
    local id = tonumber(s.key:sub(2))
    if s.vendor then
      local p, d = nearest(s.key)
      if p and D:Faction(id) ~= foe and (not vend or d < vend.d) then vend = { key = s.key, d = d, p = p } end
    elseif not s.via then
      local p, d, spots = nearest(s.key)
      if p and s.key:sub(1, 1) == "o" then
        -- (a herb, a vein: not whatever chest has one now and then)
        local c = (s.chance or 0) > 0 and s.chance or 1
        if spots >= 3 and c >= 0.02 and not boxed(s.key) then nodes[#nodes + 1] = { key = s.key, d = d, p = p, c = c } end
      elseif p and (s.chance or 0) > 0 and D:Faction(id) ~= Q.player.faction and not guards(s.key) then
        -- (a camp you can take on, that has it often enough: not one odd mob with a rate from a single kill)
        local r = D:NPC(id)
        local hi = r and (r[4] or r[3])
        if r and hi and hi <= lv + 2 and (r[5] or 0) == 0 and spots >= 5 and s.chance >= 0.05 then mobs[#mobs + 1] = { key = s.key, d = d, p = p, c = s.chance, r = s.chance < 0.995 and s.chance or 0.1 } end
      end
    end
  end
  -- (the cheapest one, when he is as near)
  do
    local _, who = PG.Vendor(item)
    local p, d
    if who then p, d = nearest("c" .. who) end
    if p and (not vend or d < vend.d + 1500) then vend = { key = "c" .. who, d = d, p = p } end
  end
  if vend then
    local cost, who = PG.Vendor(item)
    if vend.key ~= "c" .. tostring(who) then cost = nil end
    -- (some sell it only to friends of theirs)
    local fac, stand = Q.Farm.RepOf(item)
    local rep = fac and Q.Farm.ToGo(fac, stand) > 0 and Q.Farm.RepText(item) or nil
    add(L("Sold by %s", D:Name(vend.key) or "?") .. (cost and ", " .. PG.Coin(cost * n) or ""), (placeOf(vend.p) or "") .. (rep and "\n" .. rep or "") .. "\n" .. L["Click: lead me there"], function() lead(vend.key) end)
  end
  -- (how long it takes: the way there, and the kills)
  local function cost(m) return m.d / 7 + (n / max(0.05, m.r)) * 25 end
  table.sort(mobs, function(a, b) local x, y = cost(a), cost(b); if x ~= y then return x < y end return a.key < b.key end)
  table.sort(nodes, function(a, b) if (a.c >= 0.5) ~= (b.c >= 0.5) then return a.c > b.c end if a.d ~= b.d then return a.d < b.d end return a.key < b.key end)
  for i = 1, min(2, #mobs) do
    local m = mobs[i]
    add(L("Drops from %s", D:Name(m.key) or "?") .. rate(m.c), (placeOf(m.p) or "") .. "\n" .. L["Click: lead me there"], function() lead(m.key) end)
  end
  if nodes[1] then
    local m = nodes[1]
    add(L("Gather: %s", D:Name(m.key) or "?") .. rate(m.c), (placeOf(m.p) or "") .. "\n" .. L["Click: lead me there"], function() lead(m.key) end)
  end
  -- off the beasts and dragons
  local hide = D.db.skin and D.db.skin[item]
  if type(hide) == "table" and #mobs == 0 then
    local best, bc
    for i = 1, #hide - 1, 2 do
      local key, c = "c" .. hide[i], (tonumber(hide[i + 1]) or 0) / 10000
      local p, _, spots = nearest(key)
      if p and spots >= 3 and c >= 0.05 and (not bc or c > bc) then best, bc = { key = key, p = p }, c end
    end
    if best then add(L("Skinning: %s", D:Name(best.key) or "?") .. rate(bc), (placeOf(best.p) or "") .. "\n" .. L["Click: lead me there"], function() lead(best.key) end)
    elseif #hide > 1 then local k = "c" .. hide[1]; add(L("Skinning: %s", D:Name(k) or "?"), nil, function() Q:Print(L("Skinning: %s", D:Name(k) or "?")) end) end
  end
  -- a dungeon's
  if #mobs == 0 and #nodes == 0 then
    -- (there is another way than the auction house, which may have none: then a one-in-300 drop isn't worth a line)
    local had = vend ~= nil or type(hide) == "table" and #hide > 1
    local seen, odd = 0, nil
    for _, s in ipairs(D:ItemSources(item)) do
      if seen < 2 and not s.vendor and not s.via and (s.chance or 0) > 0 and not boxed(s.key) then
        local dn = dungeonOf(s.key)
        if dn and (s.chance >= 0.02 or seen == 0 and not had) then
          seen = seen + 1
          add(L("Drops from %s", D:Name(s.key) or "?") .. rate(s.chance), (D:Dungeon(dn)[1] or "") .. "\n" .. L["Click: lead me there"], function() Q.Hub.LeadTo(dn, D:Dungeon(dn)[1]) end)
        elseif not dn then odd = odd or s end
      end
    end
    -- (nobody knows his place: at least who has it)
    if seen == 0 and odd and not had then
      local who = L("Drops from %s", D:Name(odd.key) or "?") .. rate(odd.chance)
      add(who, nil, function() Q:Print(name .. ": " .. who) end)
    end
  end
  -- made
  local spell, line, mine = CN.Recipe(item)
  if spell then
    add(not _G.EyeKneed and L["Its materials"] or mine and L["Make it: materials on the shopping list"] or L["Have it made: materials on the shopping list"], GG.LineName(line), function()
      if _G.EyeKneed then shop(function() return GG.Shop(item, spell, nil, n) end, Q.Hub.MatsOf(spell)) return end
      -- (no list to put them on: said in chat)
      local p = {}
      for i, c in pairs(D.db.recipe[spell].re) do p[#p + 1] = ("%dx %s"):format(c * n, GG.Name(i)) end
      table.sort(p)
      Q:Print(name .. ": " .. table.concat(p, ", "))
    end)
  end
  return out
end
-- a click on one of them: the menu at the mouse (one way only: that one)
function CN.Go(item, n)
  local w = CN.Ways(item, max(1, n or 1))
  if #w == 0 then Q:Print(L("%s: nobody knows yet where it comes from.", GG.Name(item))) return end
  if #w == 1 then w[1][3]() return end
  GG.Choose(w)
end
-- all of it that can be bought at once
function CN.ShopAll(list)
  local before, any = Q.Hub.ListNow and Q.Hub.ListNow(), false
  for _, x in ipairs(list) do if x.left > 0 and GG.Sellable(x.item) and GG.Shopping(x.item, x.left) then any = true end end
  if any and Q.Hub.Shown() then Q.Hub.ShowList(before) end
  Q.Hub.Soon()
  return any
end

-- ------------------------------------------------------------------ on the route
-- the step that takes a quest of a chain which still asks for something you don't have: "10 Linen Cloth (3 / 10)"; nil: nothing
local cache = {}
local bags = 0
Q:On("BAG_UPDATE_DELAYED", function() bags = bags + 1 end)
function CN.Tip(s)
  if not (s and s.type == "accept" and s.quests and D:Ready()) then return nil end
  for _, id in ipairs(s.quests) do
    local t = GetTime and GetTime() or 0
    local c = cache[id]
    if not c or c.bags ~= bags or t - c.t > 30 then
      c = { bags = bags, t = t, text = false }
      cache[id] = c
      for _, ch in ipairs(AT.ClassChains()) do
        if ch.set[id] then
          local p = {}
          local want, gold = CN.Of(AT.GetChain(ch).rows)
          for _, x in ipairs(want) do if x.left > 0 then p[#p + 1] = ("%dx %s"):format(x.need, GG.Name(x.item)) .. (x.have > 0 and " (" .. L("%d of %d", x.have, x.need) .. ")" or "") end end
          if #p > 0 and gold > 0 then p[#p + 1] = PG.Coin(gold) end
          if #p > 0 then c.text = L("This quest chain asks for: %s. Get it on the way.", table.concat(p, ", ")) end
        end
      end
    end
    if c.text then return c.text end
  end
end
