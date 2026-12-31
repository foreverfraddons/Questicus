-- Questicus "Grind Mode": no quests, just mobs. Finds the places with the most mobs of your level packed together, leads
-- you round them in a loop, and stays away from casters (user 2026-12-22: "Grind Mode, that just route us an efficient
-- mob density route with minimal casters based on your level for just grinding mobs"; his choice: XP first, with a
-- switch that favours loot).
--
-- Mobs, their spawns, spells, gold and drops come from ForeverDB (npc, spw, nspell, gold, drop, skin). A place = a
-- circle of spawns: its stops (spawns within 30 yd of each other) joined into a short loop. What a place gives an hour:
-- the XP (or coin) of its mobs over the time to kill them (Learn.lua: how fast you really kill), to walk the loop and to
-- wait when you're round it before the first ones are back.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local P = Q.Planner
local GR = {}
Q.Grind = GR

-- spells of the mobs that fight from afar: a bolt or shock thrown again and again (caster), a bow / thrown weapon
-- (ranged), or a heal on itself and its friends (healer). From ForeverDB_Full's spell names, 2026-12-22
local function set(s) local t = {} for n in s:gmatch("%d+") do t[tonumber(n)] = true end return t end
local BOLT = set("8598 16583 348 421 589 594 689 707 930 970 992 1094 2136 2138 2606 2607 2608 2609 2610 2767 2941 5401 6917 6949 7951 " ..
  "8046 8050 8052 8053 8056 8058 8246 8927 8981 9053 9276 9481 9532 9574 9591 9613 9658 9672 9734 9739 10149 " ..
  "10179 10413 10452 10578 10946 11021 11084 11538 11639 11824 11839 11921 11962 11985 12058 12167 12466 12471 " ..
  "12548 12553 12675 12739 12742 13281 13322 13339 13340 13341 13342 13375 13728 13729 13748 13860 13878 13901 " ..
  "14032 14034 14145 15039 15043 15089 15096 15117 15228 15230 15232 15234 15238 15241 15242 15254 15305 15306 " ..
  "15472 15497 15498 15499 15500 15501 15506 15530 15537 15587 15605 15611 15616 15654 15659 15661 15664 15665 " ..
  "15733 15735 15790 15798 15801 15979 16006 16033 16034 16144 16168 16249 16536 16552 16554 16568 16788 16799 " ..
  "16866 17146 17149 17165 17173 17194 17195 17238 17287 17290 17393 17620 17745 17883 18164 18542 18557 19133 " ..
  "19391 19452 19729 19776 19816 20294 20295 20297 20298 20420 20623 20679 20690 20692 20695 20698 20714 20720 " ..
  "20743 20787 20791 20792 20793 20795 20800 20802 20805 20806 20807 20811 20815 20816 20819 20821 20822 20823 " ..
  "20824 20825 20826 20829 20831 20832 21027 21030 21059 21067 21077 21369 21401 21549 21667 21668 21669 21807 " ..
  "21971 22206 22273 22336 22414 22423 22713 22919 22937 23038 23102 23104 23106 23114 23268 23380 24011 24212 " ..
  "24300 24334 24435 24611 24618 24668 24680 24685 24957 25028 25053 25054 25055 25424 25497 26044 26048 26050 " ..
  "26143 26601 27737 27994 28293 28310 28969 29407 ")
local SHOT = set("6660 7978 8858 8995 8996 8997 9008 9143 9483 10277 13398 14443 15547 15607 15619 15620 15795 16000 16100 " ..
  "16496 17171 17353 18561 18649 18651 19701 20463 20735 21071 21390 21832 22121 22334 22887 22907 23073 23337 " ..
  "23391 23392 ")
local HEAL = set("139 332 547 774 913 939 959 1026 1058 1430 2052 2053 2054 2055 2090 2091 3472 3627 5187 6063 6064 6074 6075 " ..
  "6077 6078 6778 8004 8005 8362 10395 10915 10917 10965 11431 11640 11642 11986 12039 12160 12491 12492 13952 " ..
  "15493 15586 15981 15982 17137 17138 17843 20664 20701 22167 22168 22883 23381 23895 25058 25263 26097 27527 " ..
  "27532 ")
-- (mobs with no spell list of their own - many of WoW Forever's new ones: by what they're called)
local CASTER_NAME = { "mage", "shaman", "oracle", "mystic", "sorcerer", "sorceress", "warlock", "priest", "wizard", "seer", "conjurer",
  "caster", "magus", "witch", "invoker", "evoker", "geomancer", "pyromancer", "necromancer", "acolyte", "summoner", "hexxer", "channeler",
  "tidecaller", "tidehunter", "stormcaller", "spellbinder", "hydromancer", "cultist", "druid" }

function GR.Set()
  local s = Q.prefs.grind
  if type(s) ~= "table" then s = {}; Q.prefs.grind = s end
  if s.casters == nil then s.casters = "avoid" end     -- avoid | few | any
  if s.goal == nil then s.goal = "xp" end              -- xp | loot
  return s
end
-- XP or gold: 0 = only XP, 100 = only gold (the "Tune routes" page; without it the goal says it)
function GR.Mix()
  if (Q.player.level or 1) >= 60 then return 100 end
  local s = GR.Set()
  local m = tonumber(s.mix)
  return m and math.max(0, math.min(100, m)) or s.goal == "loot" and 100 or 0
end

-- ------------------------------------------------------------------ what a mob is worth
-- the level below which a mob gives no XP (classic's table)
local function zeroDiff(lv)
  if lv <= 7 then return 5 elseif lv <= 9 then return 6 elseif lv <= 11 then return 7 elseif lv <= 15 then return 8
  elseif lv <= 19 then return 9 elseif lv <= 29 then return 11 elseif lv <= 39 then return 12 elseif lv <= 44 then return 13
  elseif lv <= 49 then return 14 elseif lv <= 54 then return 15 end
  return 16
end
function GR.MobXP(lv, mob)
  if lv >= 60 then return 0 end
  local base, d = lv * 5 + 45, mob - lv
  if d >= 0 then return base * (1 + 0.05 * math.min(d, 4)) end
  return base * math.max(0, 1 - (-d) / zeroDiff(lv))
end
-- nil / "caster" / "ranged" / "healer"
local kinds = {}
function GR.KindOf(id)
  local k = kinds[id]
  if k ~= nil then return k or nil end
  local db = D.db
  local sp = db.nspell and db.nspell[id]
  k = false
  for s, w in pairs(type(sp) == "table" and sp or {}) do
    local when = type(w) == "table" and tostring(w[1]) or ""
    -- (seconds until it does it again, on average; 0 = the server's list doesn't say)
    local lo = type(w) == "table" and tonumber(w[2]) or 0
    local again = (lo + (type(w) == "table" and tonumber(w[3]) or lo)) / 2
    if when:find("c", 1, true) or when:find("a", 1, true) then
      if BOLT[s] and again <= 12 then k = "caster"; break end
      if SHOT[s] and again <= 9 then k = "ranged" end
    end
    if HEAL[s] and not k then k = "healer" end
  end
  if not k and type(sp) ~= "table" then
    local n = db.npc[id] and tostring(db.npc[id][1]):lower() or ""
    for _, word in ipairs(CASTER_NAME) do if n:find(word, 1, true) then k = "caster"; break end end
  end
  kinds[id] = k
  return k or nil
end

local TOUGH = 4                   -- a mob this many levels over you, or an elite, is a danger to stay away from
-- can you fight it for XP? "mob", "danger" (an elite / far too high, hostile) or nil
local quests
local function classify(id, n, lv)
  if type(n) ~= "table" or not (n[3] and n[4]) then return nil end
  local name = tostring(n[1] or "")
  if name == "" or name:find("[%[%]]") or name:find("DND") or name:find("DNT") then return nil end
  local db = D.db
  local side = db.nfac and db.nfac[id]
  local mine = Q.player.faction or "A"
  -- (AH = nobody's enemy: beasts and the like you may attack - if someone was seen looting one, or it's a beast)
  if side then
    -- (the other faction's people: a town or a guard post - not mobs to grind)
    if side ~= "AH" then return side ~= mine and ((n[5] or 0) > 0 or n[4] >= lv - 5) and "danger" or nil end
    local ct = db.ctype and db.ctype[id]
    if ct and ct[1] == "Critter" then return nil end
    if not ((db.gold and db.gold[id]) or (ct and ct[1] == "Beast")) then return nil end
  end
  if name:find("^Timbermaw ") then return nil end    -- (every one killed costs reputation with Timbermaw Hold)
  if db.nevent and db.nevent[id] then return nil end -- (only there during a game event)
  if n[2] and n[2] ~= "" then return nil end         -- (a title: a vendor, a trainer, a named one)
  if (db.nsvc and db.nsvc[id]) or quests[id] or (db.rarenpc and db.rarenpc[id]) then return nil end
  local ct = db.ctype and db.ctype[id]
  if ct and (ct[1] == "Critter" or ct[1] == "Totem") then return nil end
  if (n[5] or 0) > 0 or n[3] >= lv + TOUGH then return side ~= "AH" and "danger" or nil end
  if n[4] > lv + 2 then return nil end
  if lv < 60 and GR.MobXP(lv, (n[3] + n[4]) / 2) < (lv * 5 + 45) * 0.35 then return nil end
  if lv >= 60 and n[3] < 52 then return nil end
  return "mob"
end

-- coin a kill gives: the coin it carries + what a vendor pays for what it drops (what ForeverDB knows of) + its skin
-- partOf: the same in three parts { coin, what a vendor pays, what the auction house pays on top (prices you saw, less its 5%) }
-- dropsOf: { item, chance per 10000, item, chance ... } of each mob
local lootOf, partOf, dropsOf
local newPart, newDrops         -- (a search fills its own; they count from when its places do)
local coinUnit = 1                -- (an ordinary mob's coin: to weigh gold against XP)
function GR.Part(id) return partOf and partOf[id] end
function GR.Drops(id) return dropsOf and dropsOf[id] or {} end
local OFTEN = { [2] = 0.03, [4] = 0.03, [7] = 0.6 }        -- gear, materials; the rest one in ten
local SELLS = { [0] = true, [2] = true, [3] = true, [4] = true, [5] = true, [7] = true }
local function buildLoot(cands)
  lootOf, newPart, newDrops = {}, {}, {}
  local db = D.db
  for id in pairs(cands) do
    local g = db.gold and db.gold[id]
    lootOf[id] = type(g) == "table" and tonumber(g[1]) or 0
    newPart[id] = { lootOf[id], 0, 0 }
  end
  local function sell(item)
    local p = db.iprice and db.iprice[item]
    return type(p) == "table" and tonumber(p[2]) or 0
  end
  local function add(id, item, chance, v, more)
    local f = math.min(1, (chance or 0) / 10000)
    local p, d = newPart[id], newDrops[id]
    lootOf[id] = lootOf[id] + v * f
    -- (many rates were counted from a handful of kills, "50%" for a scroll: no more than such things really drop)
    p[2], p[3] = p[2] + v * f, p[3] + more * math.min(f, OFTEN[(D:Item(item) or {})[5] or 0] or 0.1)
    if not d then d = {}; newDrops[id] = d end
    d[#d + 1], d[#d + 2] = item, chance or 0
  end
  -- (more: what the auction house pays over the vendor)
  local function more(item, v)
    local PG = Q.ProfGuide
    if not PG then return 0 end
    -- (an hour's farming is counted in what sells every day: materials, food, potions, gear. A recipe, a bag, a crate or a page that drops once in
    -- a hundred mobs, or was seen from three, isn't an income)
    local r = D:Item(item)
    if not r or not SELLS[r[5]] then return 0 end
    local a = PG.Worth(item)
    return a and math.max(0, a * 0.95 - v) or 0
  end
  for item, t in pairs(db.drop or {}) do
    GR.tick()
    if type(t) == "table" then
      local v, m
      for i = 1, #t - 1, 2 do
        if cands[t[i]] then
          if not v then v = sell(item); m = more(item, v) end
          add(t[i], item, t[i + 1], v, m)
        end
      end
    end
  end
  local skins = Q.Quests and Q.Quests.Skills and Q.Quests.Skills()
  if skins and skins[393] then
    for item, t in pairs(db.skin or {}) do
      GR.tick()
      local v, m
      for i = 1, #t - 1, 2 do
        if cands[t[i]] then
          if not v then v = sell(item); m = more(item, v) end
          add(t[i], item, t[i + 1], v, m)
        end
      end
    end
  end
  local sum, n = 0, 0
  for _, v in pairs(lootOf) do if v > 0 then sum, n = sum + v, n + 1 end end
  coinUnit = n > 0 and math.max(1, sum / n) or 1
end

-- ------------------------------------------------------------------ finding the places
local OPEN = { [0] = true, [1] = true }      -- Eastern Kingdoms and Kalimdor (WoW Forever's new zones are on them too)
local CELL, RUN = 60, 7           -- yards of a search square; running speed
local floor, sqrt = math.floor, math.sqrt
-- every so many turns of a loop: a look at the clock
local turns = 0
local pause
local function tick() turns = turns + 1; if turns >= 150 then turns = 0; pause() end end
function pause() if GR.co and coroutine.running() == GR.co and debugprofilestop and debugprofilestop() - (GR.slice or 0) > 8 then coroutine.yield() end end

GR.tick = tick
-- a short loop through the stops: nearest next, then uncrossed (2-opt)
local function loop(stops)
  local n = #stops
  if n < 3 then return n == 2 and 2 * sqrt((stops[1].x - stops[2].x) ^ 2 + (stops[1].y - stops[2].y) ^ 2) or 0 end
  local function d(a, b) return sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
  for i = 1, n - 1 do
    local best, bd = i + 1, nil
    for j = i + 1, n do local v = d(stops[i], stops[j]); if not bd or v < bd then best, bd = j, v end end
    stops[i + 1], stops[best] = stops[best], stops[i + 1]
  end
  local better, turn = true, 0
  while better and turn < 20 do
    better, turn = false, turn + 1
    for i = 1, n - 1 do
      for j = i + 2, n do
        local a, b, c, e = stops[i], stops[i + 1], stops[j], stops[j % n + 1]
        if a ~= e and d(a, c) + d(b, e) < d(a, b) + d(c, e) - 0.01 then
          local lo, hi = i + 1, j
          while lo < hi do stops[lo], stops[hi] = stops[hi], stops[lo]; lo, hi = lo + 1, hi - 1 end
          better = true
        end
      end
    end
  end
  local len = 0
  for i = 1, n do len = len + d(stops[i], stops[i % n + 1]) end
  return len
end

local function key(x, y) return floor(x / CELL) * 100000 + floor(y / CELL) end
-- how much a mob counts against the ones you want: casters (the setting), mobs that shoot or heal a little less
local COUNTS = { avoid = { caster = 0.15, ranged = 0.6, healer = 0.5 }, few = { caster = 0.6, ranged = 0.85, healer = 0.8 }, any = {} }

-- what the spawns around (x, y) give: { x, y, r, n, stops, xph, cph, casters (share), mobs = { {id, n}... }, lo, hi } or nil
local function measure(grid, cx, cy, r, lv, mix, count)
  local pts, taken, danger = {}, {}, 0
  local reach = math.ceil(r / CELL)
  local gx, gy = floor(cx / CELL), floor(cy / CELL)
  for ix = gx - reach, gx + reach do
    for iy = gy - reach, gy + reach do
      local c = grid[ix * 100000 + iy]
      if c then
        for _, s in ipairs(c) do
          local dx, dy = s[1] - cx, s[2] - cy
          if dx * dx + dy * dy <= r * r then
            if s[3] == 0 then
              local k = "d" .. (floor(s[1] / 4) * 100000 + floor(s[2] / 4))
              if not taken[k] then taken[k] = true; danger = danger + 1 end
            else
              -- (one spawn that can be any of several mobs is listed under each of them: one mob stands there)
              local k = floor(s[1] / 4) * 100000 + floor(s[2] / 4)
              local t = taken[k]
              if t then t.ids[#t.ids + 1] = s[3] else
                t = { x = s[1], y = s[2], ids = { s[3] } }
                taken[k] = t
                pts[#pts + 1] = t
              end
            end
          end
        end
      end
    end
  end
  local n = #pts
  if n < 6 then return nil end
  local xp, coin, ttk, want, casters, by = 0, 0, 0, 0, 0, {}
  local lo, hi
  for _, p in ipairs(pts) do
    local f = 1 / #p.ids
    for _, id in ipairs(p.ids) do
      local m = D.db.npc[id]
      local ml = (m[3] + m[4]) / 2
      local kind = GR.KindOf(id)
      local w = kind and count[kind] or 1
      local t = (Q.Learn and Q.Learn:TTK(ml - lv) or 12) * (kind == "caster" and 1.15 or kind == "healer" and 1.25 or 1)
      xp, coin, ttk, want = xp + GR.MobXP(lv, ml) * f, coin + (lootOf[id] or 0) * f, ttk + t * f, want + w * f
      if kind == "caster" then casters = casters + f end
      by[id] = (by[id] or 0) + f
      lo, hi = math.min(lo or m[3], m[3]), math.max(hi or m[4], m[4])
    end
  end
  -- stops: spawns within 30 yd of one another
  local stops = {}
  for _, p in ipairs(pts) do
    local near
    for _, s in ipairs(stops) do
      if (s.x - p.x) ^ 2 + (s.y - p.y) ^ 2 <= 900 then near = s; break end
    end
    if near then
      near.n = near.n + 1
      near.x, near.y = near.x + (p.x - near.x) / near.n, near.y + (p.y - near.y) / near.n
    else stops[#stops + 1] = { x = p.x, y = p.y, n = 1 } end
  end
  if #stops > 40 then return nil end
  local len = loop(stops)
  -- a round: the kills, your usual pause after each (looting, resting) and the loop on foot; not shorter than the mobs
  -- take to come back. The pause is Learn.lua's (it measures yours) without the walk to the next mob in it, about 5 s:
  -- how far apart the mobs stand here is what the loop says
  local rest = math.max(4, (Q.Learn and Q.Learn:Gap() or 14) - 5)
  local round = math.max(ttk + n * rest + len / RUN * 1.25, 330)
  local good = (want / n) * (1 - math.min(0.7, danger / n))
  -- (vx, vc: how good it is for XP and for gold, against an ordinary mob)
  local vx, vc = xp / round * 3600 * good / (lv * 5 + 45), coin / round * 3600 * good / coinUnit
  return { round = round, vx = vx, vc = vc, x = cx, y = cy, r = r, n = n, stops = stops, xph = xp / round * 3600, cph = coin / round * 3600, casters = casters / n,
    danger = danger, by = by, lo = lo, hi = hi, len = len, score = (1 - mix) * vx + mix * vc }
end

-- the pool in the order your settings give it: too far away last, then those with too many casters. Returns the first `most` that fit
function GR.Pick(most)
  local s0, m = GR.Set(), GR.Mix() / 100
  local far = tonumber(s0.far)
  for _, s in ipairs(GR.pool or {}) do
    s.score = (1 - m) * s.vx + m * s.vc
    -- (the way there comes off the first hour)
    s.rank = s.score * (1 - math.min(0.75, s.go / 3600))
    -- (casters to be avoided: a place with more than a few comes after every other, however rich it is)
    s.many = s0.casters == "avoid" and s.casters > 0.2
    s.out = far ~= nil and s.go > far * 60 + 30
  end
  table.sort(GR.pool or {}, function(a, b)
    if a.out ~= b.out then return not a.out end
    if a.many ~= b.many then return not a.many end
    if a.rank ~= b.rank then return a.rank > b.rank end
    if a.x ~= b.x then return a.x < b.x end
    return a.y < b.y
  end)
  local out = {}
  for _, s in ipairs(GR.pool or {}) do if not s.out and #out < (most or 12) then out[#out + 1] = s end end
  return out
end
-- a setting of the search: the places you have are put in order at once, the search itself follows when you let go
local tuned = 0
function GR.Tune(k, v)
  local s = GR.Set()
  s[k] = v
  if k == "goal" then s.mix = nil elseif k == "mix" then s.goal = (v or 0) >= 50 and "loot" or "xp" end
  if GR.pool then GR.list = GR.Pick() end
  tuned = tuned + 1
  local mine = tuned
  Q.After(0.8, function() if tuned == mine then GR.Search() end end)
  GR.Refresh()
end
-- the places for you, best first (up to `most`): Find() works at once, FindAsync(fn) in slices
function GR.Find(most)
  local db = D.db
  if not (db and db.npc and db.spw) then return {} end
  local set0, lv = GR.Set(), Q.player.level
  local mix = GR.Mix() / 100
  local count = COUNTS[set0.casters] or COUNTS.avoid
  if not quests then
    local list = {}                   -- (kept once it's whole: a new search can cut this one short)
    for _, t in ipairs({ db.qg or {}, db.qe or {} }) do
      for _, l in pairs(t) do
        tick()
        for _, k in ipairs(type(l) == "table" and l or { l }) do
          local id = tostring(k):match("^c(%d+)$")
          if id then list[tonumber(id)] = true end
        end
      end
    end
    quests = list
  end
  local cands, danger = {}, {}
  for id, n in pairs(db.npc) do
    tick()
    local c = classify(id, n, lv)
    if c == "mob" then cands[id] = true elseif c == "danger" then danger[id] = true end
  end
  pause()
  buildLoot(cands)
  pause()
  -- every spawn on the open continents, in squares: { x, y, id (0 = danger) }
  local worlds = {}
  local function put(id, mark)
    for _, r in ipairs(db.spw["c" .. id] or {}) do
      local map = r[1]
      if OPEN[map] then
        local g = worlds[map]
        if not g then g = {}; worlds[map] = g end
        for i = 2, #r - 1, 2 do
          local k = key(r[i], r[i + 1])
          local c = g[k]
          if not c then c = {}; g[k] = c end
          c[#c + 1] = { r[i], r[i + 1], mark }
          tick()
        end
      end
    end
  end
  for id in pairs(cands) do put(id, id) end
  pause()
  for id in pairs(danger) do put(id, 0) end
  pause()
  local here = P.Here and P.Here() or D:PlayerPos()
  local out = {}
  for map, g in pairs(worlds) do
    -- the squares with the most mobs you want around them (3 x 3)
    local sums = {}
    for k, c in pairs(g) do
      tick()
      local v = 0
      for _, s in ipairs(c) do
        if s[3] ~= 0 then local kind = GR.KindOf(s[3]); v = v + (kind and count[kind] or 1) end
      end
      if v > 0 then sums[k] = v end
    end
    local tops = {}
    for k in pairs(sums) do
      tick()
      local v = 0
      for dx = -1, 1 do for dy = -1, 1 do v = v + (sums[k + dx * 100000 + dy] or 0) end end
      if v >= 6 then tops[#tops + 1] = { k, v } end
    end
    table.sort(tops, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local used, tried = {}, 0
    for _, t in ipairs(tops) do
      if tried >= 60 then break end
      local gx, gy = floor(t[1] / 100000), t[1] - floor(t[1] / 100000) * 100000
      -- (squares with a negative y: floor(y / CELL) was added to a multiple of 100000)
      if gy > 50000 then gx, gy = gx + 1, gy - 100000 end
      local cx, cy = (gx + 0.5) * CELL, (gy + 0.5) * CELL
      local far = true
      for _, u in ipairs(used) do if (u[1] - cx) ^ 2 + (u[2] - cy) ^ 2 < 250 ^ 2 then far = false; break end end
      -- (up to level 20: not in the other faction's own lands - its towns and guards are all round you there)
      if far and lv < 20 and D.ZoneAt then
        local z = D:ZoneAt(map, cx, cy)
        local a = z and db.area and db.area[z]
        local own = type(a) == "table" and tonumber(a[5]) or 0
        if own == ((Q.player.faction == "H" or Q.player.faction == "Horde") and 2 or 4) then far = false end
      end
      if far then
        tried = tried + 1
        used[#used + 1] = { cx, cy }
        local best
        for _, r in ipairs({ 80, 120, 170 }) do
          local m = measure(g, cx, cy, r, lv, mix, count)
          if m and (not best or m.score > best.score) then best = m end
          pause()
        end
        if best then
          best.i = map
          -- the way there comes off the first hour
          local go = 2400                     -- (another continent: the boat, and the way at both ends)
          if here and here.i == map then
            local ok, sec = pcall(P.travel, here, { i = map, x = cx, y = cy }, lv)
            go = ok and tonumber(sec) or sqrt((here.x - cx) ^ 2 + (here.y - cy) ^ 2) / RUN
          end
          best.go = go
          out[#out + 1] = best
        end
      end
    end
  end
  GR.pool, partOf, dropsOf = out, newPart, newDrops
  GR.Pick()
  for i = #out, math.max(most or 12, 40) + 1, -1 do out[i] = nil end
  for _, s in ipairs(out) do
    s.mobs, s.pay = {}, { 0, 0, 0 }
    for id, n in pairs(s.by) do
      s.mobs[#s.mobs + 1] = { id, n }
      for k = 1, 3 do s.pay[k] = s.pay[k] + n * (partOf[id] and partOf[id][k] or 0) / s.round * 3600 end
    end
    table.sort(s.mobs, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    s.by = nil
  end
  return GR.Pick(most)
end
local driver = Q.Worker()
GR.driver = driver
driver:Hide()
driver:SetScript("OnUpdate", function(self)
  if not GR.co then self:Hide(); return end
  GR.slice = debugprofilestop and debugprofilestop() or 0
  local ok, err = coroutine.resume(GR.co)
  if coroutine.status(GR.co) == "dead" then
    GR.co = nil
    self:Hide()
    if not ok then GR.finding = nil end
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end)
function GR.FindAsync(fn)
  if _G.QUESTICUS_SYNC or not coroutine then fn(GR.Find()); return end
  GR.co = coroutine.create(function() fn(GR.Find()) end)
  driver:Show()
end

-- ------------------------------------------------------------------ the mode
-- Q.char.gmode = { i, stops = { { x, y, n } }, at = the stop you're on, mobs = { ids }, lo, hi, lv, name, xph, cph }
function GR.On()
  local g = Q.char and Q.char.gmode
  if type(g) ~= "table" then return nil end
  -- (a saved spot is checked once: a damaged one ends the mode)
  if GR.checked ~= g then
    local good = type(g.i) == "number" and type(g.stops) == "table" and g.stops[1] ~= nil
    for _, s in ipairs(good and g.stops or {}) do
      if type(s) ~= "table" or type(s.x) ~= "number" or type(s.y) ~= "number" then good = false end
    end
    if not good then Q.char.gmode = nil; return nil end
    g.at = math.max(1, math.min(#g.stops, floor(tonumber(g.at) or 1)))
    g.xph, g.cph, g.lv, g.lo, g.hi = tonumber(g.xph) or 0, tonumber(g.cph) or 0, tonumber(g.lv), tonumber(g.lo), tonumber(g.hi)
    local mobs = {}
    for _, m in ipairs(type(g.mobs) == "table" and g.mobs or {}) do if type(m) == "number" then mobs[#mobs + 1] = m end end
    g.mobs = mobs
    for _, s in ipairs(g.stops) do s.n = tonumber(s.n) or 1 end
    GR.checked = g
  end
  if Q.char.dmode or Q.char.emode or Q.char.xmode then Q.char.gmode = nil; return nil end   -- (another mode was picked)
  if P.Syncing and P.Syncing() then return nil end
  return g
end
local function mobNames(g, most)
  local t = {}
  for k, id in ipairs(g.mobs or {}) do if k <= (most or 2) then t[#t + 1] = D:Name("c" .. id) end end
  return table.concat(t, ", ")
end
GR.MobNames = mobNames
function GR.IsMob(id)
  local g = GR.On()
  if not g then return false end
  if GR.mobSetOf ~= g then
    GR.mobSetOf, GR.mobSet = g, {}
    for _, m in ipairs(g.mobs or {}) do GR.mobSet[m] = true end
  end
  return GR.mobSet[id] or false
end
-- the route while grinding: the stop you're on, then the next ones round the loop
local LAPS = 5
function GR.Steps()
  local g = GR.On()
  if not g then return nil end
  local n, steps = #g.stops, {}
  local names = mobNames(g)
  for k = 0, math.min(LAPS, n - 1) do
    local idx = (g.at - 1 + k) % n + 1
    local s = g.stops[idx]
    local task = { key = "grind:" .. idx, grind = true, icon = "kill", short = L("Grind: %s", names),
      text = L("Grind: %s", Q.Color(T.HEX.gold, names)) .. Q.Color(T.HEX.dim, "  " .. L("(stop %d of %d, about %d here)", idx, n, s.n or 1)), why = {} }
    if k == 0 then
      task.why[1] = L("Level %d-%d mobs, close together - the loop starts over when you're round it.", g.lo or 1, g.hi or 1)
      local r = GR.Rate()
      if r then task.why[2] = r end
    end
    steps[#steps + 1] = { type = "task", task = task, key = "task:" .. task.key, quests = {}, titles = {}, why = task.why,
      point = { i = g.i, x = s.x, y = s.y } }
  end
  return steps
end

-- XP an hour since you started here (your own, quests handed in meanwhile too)
function GR.Rate()
  local s = GR.session
  if not s then return nil end
  local t = s.time                    -- (seconds spent there: not while paused or away)
  if t < 120 or s.xp <= 0 then return nil end
  return L("So far: %s XP an hour", GR.Num(s.xp / t * 3600))
end
function GR.Num(v)
  if v >= 10000 then return ("%.0fk"):format(v / 1000) elseif v >= 1000 then return ("%.1fk"):format(v / 1000) end
  return tostring(floor(v + 0.5))
end
Q:On("PLAYER_XP_UPDATE", function()
  local s = GR.session
  local xp, max = UnitXP and UnitXP("player"), UnitXPMax and UnitXPMax("player")
  if Q.Secret(xp) or Q.Secret(max) or type(xp) ~= "number" then return end
  if s and s.last then
    local gain = xp - s.last
    if gain < 0 then gain = gain + (s.max or 0) end
    if gain > 0 and s.near then s.xp = s.xp + gain end
  end
  if s then s.last, s.max = xp, type(max) == "number" and max or nil end
end)
local function newSession()
  local xp, max = UnitXP and UnitXP("player"), UnitXPMax and UnitXPMax("player")
  GR.session = { time = 0, xp = 0, last = not Q.Secret(xp) and xp or nil, max = not Q.Secret(max) and max or nil }
end

function GR.Start(s)
  if P.Syncing and P.Syncing() then Q:Print(L["You follow your party leader's route - stop following first (/qc sync)."]) return end
  Q.char.dmode, Q.char.dwing, Q.char.emode, Q.char.xmode, Q.char.farm = nil, nil, nil, nil, nil
  Q.char.paused = nil
  local g = { i = s.i, stops = {}, mobs = {}, lo = s.lo, hi = s.hi, lv = Q.player.level, xph = s.xph, cph = s.cph, at = 1, cx = s.x, cy = s.y }
  for k, st in ipairs(s.stops) do g.stops[k] = { x = floor(st.x + 0.5), y = floor(st.y + 0.5), n = st.n } end
  for k, m in ipairs(s.mobs) do g.mobs[k] = m[1] end
  -- from the stop nearest you
  local here = D:PlayerPos()
  if here and here.i == g.i then
    local bd
    for k, st in ipairs(g.stops) do
      local d = (st.x - here.x) ^ 2 + (st.y - here.y) ^ 2
      if not bd or d < bd then g.at, bd = k, d end
    end
  end
  Q.char.gmode = g
  Q.Arrow.PickedMode()
  GR.told, GR.reached, GR.left, GR.other = nil, nil, nil, nil
  if Q.Guide then Q.Guide.focus = 1 end
  newSession()
  Q:Print(L("Grind mode: %s. The guide's crossed swords, or /qc grind stop, goes back to your quests.", mobNames(g)))
  P:ModeChanged()
  Q:Send("QC_GMODE_CHANGED", true)
end
function GR.Stop(quiet, later)
  if not Q.char.gmode then return end
  local r = GR.Rate()
  Q.char.gmode, GR.session = nil, nil
  if Q.Arrow then Q.Arrow.Pressed(true) end       -- (back to the menu, not to the route: nothing leads)
  if not quiet then Q:Print(L["Grind mode off - back to your normal route."] .. (r and (" " .. r .. ".") or "")) end
  if not later then P:ModeChanged() end
  Q:Send("QC_GMODE_CHANGED", false)
end

function GR.Next()
  local g = GR.On()
  if not g then return end
  GR.left = g.stops[g.at]
  g.at = g.at % #g.stops + 1
  GR.reached, GR.other = nil, nil
  if Q.Guide then Q.Guide.focus = 1 end
  P:Build()
end
-- on to the next stop: you've been at this one and nothing has fought you for a few seconds (longer where more mobs
-- stand), or you walked on to the next one yourself
function GR.Tick()
  local g = GR.On()
  if not g or P.Paused() then return end
  local now = GetTime and GetTime() or 0
  if not GR.session then newSession() end
  local here = D:PlayerPos()
  -- (time and XP count while you're at the place: within 400 yd of the stop you're on)
  local ss, st = GR.session, g.stops[g.at]
  ss.near = here ~= nil and here.i == g.i and (st.x - here.x) ^ 2 + (st.y - here.y) ^ 2 <= 160000
  if ss.near and ss.seen then ss.time = ss.time + math.max(0, math.min(3, now - ss.seen)) end
  ss.seen = now
  if (InCombatLockdown and InCombatLockdown()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or (UnitOnTaxi and UnitOnTaxi("player")) then
    GR.calm = now
    return
  end
  if not (here and here.i == g.i) then return end
  local s = g.stops[g.at or 1]
  if not s or #g.stops < 2 then return end
  local function within(st, r) return (st.x - here.x) ^ 2 + (st.y - here.y) ^ 2 <= r * r end
  if within(s, 12) and GR.reached ~= s then GR.reached, GR.calm = s, now end
  -- (its middle can be a rock or deep water: 15 quiet seconds close by will do)
  if not within(s, 25) or GR.nearAt == nil or GR.nearStop ~= s then GR.nearAt, GR.nearStop = within(s, 25) and now or nil, s end
  if GR.nearAt and now - math.max(GR.nearAt, GR.calm or 0) >= 15 then GR.Next(); return end
  if GR.reached == s and now - (GR.calm or now) >= math.min(9, 4 + (s.n or 1)) then GR.Next(); return end
  -- (at another stop of the loop for a few seconds - you walked on, or pointed the arrow at it: go on from there. Not
  -- the one you just left, and not one you only run past)
  if GR.left and not within(GR.left, 25) then GR.left = nil end
  local other
  if not within(s, 25) then
    for k, o in ipairs(g.stops) do
      if k ~= g.at and o ~= GR.left and within(o, 20) then other = k; break end
    end
  end
  if other ~= GR.other then GR.other, GR.otherAt = other, now end
  if other and now - GR.otherAt >= 7 then
    g.at, GR.reached, GR.calm, GR.other, GR.left = other, g.stops[other], now, nil, nil
    if Q.Guide then Q.Guide.focus = 1 end
    P:Build()
  end
end
do
  local acc, n = 0, 0
  local f = Q.Worker()
  GR.ticker = f
  f:SetScript("OnUpdate", function(_, el)
    acc = acc + (el or 0)
    if acc < 1 then return end
    acc = 0
    if Q.char and Q.char.gmode then
      GR.Tick()
      n = n + 1
      if n % 10 == 0 then GR.Refresh() end      -- (the window's "so far")
    end
  end)
end
Q:On("PLAYER_LEVEL_UP", function()
  Q.After(2, function()
    local g = GR.On()
    if g and not GR.told and Q.player.level >= (g.lv or 1) + 3 then
      GR.told = true
      Q:Print(L["Grind mode: you've outgrown these mobs a little - the grind window has better places for your level (/qc grind)."])
    end
  end)
end)

-- ------------------------------------------------------------------ the window: the best places for you
local win, rows = nil, {}
local ROWS, ROW_H = 8, 40
local function coin(c)
  c = floor(c + 0.5)
  local g, s = floor(c / 10000), floor(c / 100) % 100
  if g > 0 then return L("%dg %ds", g, s) end
  return s > 0 and L("%ds", s) or L("%dc", c)
end
local function zoneOf(s)
  local z = D:ZoneAt(s.i, s.x, s.y)
  local zn = z and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(z)
  if type(zn) == "string" and zn ~= "" then return zn end
  local m = P.MapOf({ i = s.i, x = s.x, y = s.y })
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return info and info.name or L["Unknown"]
end
local CASTERS = { avoid = "Casters: avoid", few = "Casters: a few", any = "Casters: any" }
local NEXT = { avoid = "few", few = "any", any = "avoid" }
-- (the same place: its middle - the XP an hour changes with how fast you kill)
local function sameSpot(g, s)
  return g ~= nil and g.i == s.i and g.cx == s.x and g.cy == s.y
end
GR.Same, GR.ZoneOf, GR.Coin = sameSpot, zoneOf, coin
local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, win)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", 10, -76 - (i - 1) * (ROW_H + 2))
  r:SetPoint("TOPRIGHT", -10, -76 - (i - 1) * (ROW_H + 2))
  T.RFill(r, { T.c.bg2[1], T.c.bg2[2], T.c.bg2[3], 0.8 }, 6)
  r.hl = T.Glow(r, 0.07)
  r.name = T.Text(r, 12, T.c.text)
  r.name:SetPoint("TOPLEFT", 8, -5)
  r.name:SetPoint("TOPRIGHT", r, "TOPRIGHT", -96, -5)
  r.name:SetWordWrap(false)
  r.sub = T.Text(r, 10, T.c.dim)
  r.sub:SetPoint("BOTTOMLEFT", 8, 6)
  r.sub:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -96, 6)
  r.sub:SetWordWrap(false)
  r.val = T.Text(r, 13, T.c.gold)
  r.val:SetPoint("RIGHT", -8, 0)
  r.val:SetJustifyH("RIGHT")
  r:SetScript("OnClick", function(self)
    if not self.s then return end
    if sameSpot(GR.On(), self.s) then GR.Stop() else GR.Start(self.s) end
    GR.Refresh()
  end)
  r:SetScript("OnEnter", function(self)
    local s = self.s
    if not s then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(zoneOf(s), 1, 0.82, 0)
    for k = 1, math.min(6, #s.mobs) do
      local id, n = s.mobs[k][1], math.max(1, floor(s.mobs[k][2] + 0.5))
      local npc = D.db.npc[id]
      local kind = GR.KindOf(id)
      local lvs = npc[3] == npc[4] and tostring(npc[3]) or (npc[3] .. "-" .. npc[4])
      GameTooltip:AddLine(n .. "x " .. D:Name("c" .. id) .. " (" .. lvs .. ")"
        .. (kind == "caster" and (" - " .. L["caster"]) or kind == "ranged" and (" - " .. L["shoots"]) or kind == "healer" and (" - " .. L["heals"]) or ""), 0.9, 0.9, 0.9)
    end
    GameTooltip:AddLine(L("About %d mobs at %d stops, a loop of %d yards", s.n, #s.stops, floor(s.len + 0.5)), 0.7, 0.7, 0.7, true)
    if s.xph > 0 then GameTooltip:AddLine(L("About %s XP and %s an hour, killing at your usual speed", GR.Num(s.xph), coin(s.cph)), 0.7, 0.7, 0.7, true)
    else GameTooltip:AddLine(L("About %s an hour, killing at your usual speed", coin(s.cph)), 0.7, 0.7, 0.7, true) end
    if s.danger > 0 then GameTooltip:AddLine(L("Careful: %d elites, much higher mobs or enemy guards close by", s.danger), 1, 0.5, 0.4, true) end
    GameTooltip:AddLine(sameSpot(GR.On(), s) and L["You're grinding here - click to stop"] or L["Click: grind here"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end
function GR.Refresh()
  if not (win and win:IsShown()) then return end
  local set0 = GR.Set()
  local list = GR.list or {}
  local g = GR.On()
  local loot = GR.Mix() >= 50
  for i = 1, ROWS do
    local r, s = row(i), list[i]
    r.s = s
    if s then
      local names = {}
      for k = 1, math.min(3, #s.mobs) do names[k] = D:Name("c" .. s.mobs[k][1]) end
      r.name:SetText((sameSpot(g, s) and "|cffffd100> |r" or "") .. zoneOf(s) .. ": " .. table.concat(names, ", "))
      r.sub:SetText(L("Level %d-%d", s.lo, s.hi) .. "  -  " .. L("%d%% casters", floor(s.casters * 100 + 0.5)) .. "  -  "
        .. (s.go >= 1200 and L["far away"] or L("%d min away", math.max(1, floor(s.go / 60 + 0.5)))))
      r.val:SetText(loot and L("%s/h", coin(s.cph)) or L("%s XP/h", GR.Num(s.xph)))
      r:Show()
    else r:Hide() end
  end
  win.goal:SetText(loot and L["Goal: loot"] or L["Goal: XP"])
  win.casters:SetText(L[CASTERS[set0.casters] or CASTERS.avoid])
  win.stop:SetShown(g ~= nil)
  local note
  if GR.finding then note = L["Looking for the best places..."]
  elseif not (D.db and D.db.npc and D.db.spw) then note = L["Questicus needs the ForeverDB addon for its quest data."]
  elseif #list == 0 then note = L["No good place found for your level with these settings."]
  elseif g then note = L("Grinding: %s", GR.MobNames(g)) .. (GR.Rate() and ("  -  " .. GR.Rate()) or "")
  else note = L["Mobs of your level, packed close together, best place first. Click one and the arrow leads you round it."] end
  win.note:SetText(note)
end
-- the list for where you are now: worked out again after a level, on another continent, or when it's old
function GR.Fresh()
  if GR.finding or InCombatLockdown and InCombatLockdown() then return end
  local s, p = GR.stamp, D:PlayerPos()
  local now = GetTime and GetTime() or 0
  if GR.list ~= nil and s and s.lv == Q.player.level and (not p or s.i == nil or s.i == p.i) and now - s.t < 600 then return end
  GR.Search()
end
function GR.Search()
  GR.finding = true
  local p = D:PlayerPos()
  GR.stamp = { lv = Q.player.level, i = p and p.i, t = GetTime and GetTime() or 0 }
  GR.Refresh()
  GR.FindAsync(function(list) GR.list, GR.finding = list, nil; GR.Refresh(); Q:Send("QC_GRIND_LIST") end)
end
function GR.Show()
  if Q.Hub and Q.Hub.Take("farm", "mobs") then return end
  if not win then
    win = T.Window("QuesticusGrind", 420, 76 + ROWS * (ROW_H + 2) + 40, "Grind mode", nil)
    win.note = T.Text(win, 11, T.c.dim)
    win.note:SetPoint("TOPLEFT", 14, -32)
    win.note:SetPoint("TOPRIGHT", -14, -32)
    win.note:SetHeight(40)
    win.note:SetJustifyV("TOP")
    win.goal = T.Button(win, "Goal: XP", 110, 22)
    win.goal:SetPoint("BOTTOMLEFT", 10, 10)
    win.goal.tip = "XP: the most XP an hour. Loot: the most coin an hour - gold, what vendors pay for the drops, skins if you skin."
    win.goal:SetScript("OnClick", function()
      local s = GR.Set()
      s.goal, s.mix = s.goal == "loot" and "xp" or "loot", nil
      GR.Search()
    end)
    win.casters = T.Button(win, "Casters: avoid", 130, 22)
    win.casters:SetPoint("LEFT", win.goal, "RIGHT", 6, 0)
    win.casters.tip = "How many casters a place may have: avoid them, a few, or don't care."
    win.casters:SetScript("OnClick", function()
      local s = GR.Set()
      s.casters = NEXT[s.casters] or "few"
      GR.Search()
    end)
    win.stop = T.Button(win, "Stop grinding", 130, 22)
    win.stop:SetPoint("BOTTOMRIGHT", -10, 10)
    win.stop:SetScript("OnClick", function() GR.Stop(); GR.Refresh() end)
  end
  if Q.Bosses and Q.Bosses.Front then Q.Bosses.Front(win) else win:Show() end
  GR.Search()
end
function GR.Toggle()
  if Q.Hub and not Q.Hub.Cfg().own then Q.Hub.FlipTab("farm", "mobs"); return end
  if win and win:IsShown() then win:Hide() else GR.Show() end end
Q:On("QC_PLAN_UPDATED", function() GR.Refresh() end)
Q:On("PLAYER_LEVEL_UP", function() Q.After(3, function() if win and win:IsShown() then GR.Search() end end) end)
Q:Command("grind", "grind mode: the best places to kill mobs of your level, round and round (/qc grind stop ends it)", function(arg)
  if type(arg) == "string" and arg:lower():find("stop") then
    if Q.char.gmode then GR.Stop() else Q:Print(L["Grind mode isn't on."]) end
    return
  end
  GR.Toggle()
end)
