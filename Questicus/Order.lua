-- The order of the whole route (user 2026-12-23, screenshot: flight master, back up to Thrall for his quest, down past the
-- flight master again to do it: "it would be more effective to get the quest from thrall then grab the flight path on the
-- way ... make sure we are being the most efficient with our users time").
-- Planner.lua picks the route one action at a time: always the best from where the one before leaves you. That says well
-- what's worth doing, but it never sees that two good picks in a row can walk the same street twice. So when it's done,
-- the same actions are put in the order that takes the least time altogether:
--   what has to come first still does (pick up - do - hand in, a chain's quests, your focus, "do this next",
--   what's inside a dungeon and its run, a step the author tied to another);
--   the new order is played through like the real route, and only taken when it's valid and really saves time.
-- Objectives in one place that come together this way are done in one go.
local Q = Questicus
local P, D, QS = Q.Planner, Q.Data, Q.Quests
local O = {}
P.Order = O

O.MIN = 8                 -- seconds a new order has to save
O.LATE = 1                -- what XP that comes later costs: seconds later, by its share of the route's XP
O.STICK = 200             -- the step you're on stays first unless another order saves clearly more than this: no turning round
O.LONGER = 60             -- seconds the whole route may take longer when its XP comes that much sooner
O.BOAT = 800              -- seconds a further trip to another continent has to save (the planner reckons its way back too short)
O.TRIES = 12              -- orders tried until one can really be done that way (a full quest log ...)
local BUNDLE = 220        -- (Planner.lua: objective areas this close are done together)
local MAXSEG = 14         -- steps moved in one piece at most
local yield = P.MaybeYield

local function copy(t) local o = {}; for k, v in pairs(t) do o[k] = v end return o end

-- ------------------------------------------------------------------ as the planner picks
-- one action as it goes onto the route: with what was known then (its work, and what a pick-up needed)
function O.Note(acts, st, a, alt)
  local S = P.sim
  local x = { a = copy(a), alt = alt, n = #acts + 1 }
  local walk = a.point and S.travel(st.pos, a.point, st.level) or 0
  if a.type == "accept" then x.work = 5
  elseif a.type == "turnin" then x.work = 6
  else x.work = math.max(0, (a.t or 0) - walk) end
  -- where you are when it's done (objectives: their middle)
  local c = a.type == "complete" and a.parts and a.parts[1] and a.parts[1].centre
  x.at = c and a.point and c.i == a.point.i and D.Dist(c, a.point) < 500 and c or a.point
  if a.type == "accept" then x.level = st.level end
  -- the XP it brings (objectives: their kills)
  x.xp = a.type == "turnin" and (QS.RewardXP(a.id, st.level) or 0) or 0
  -- (a flight path serves every step after it: as much as the planner thinks it's worth, so it's taken the first time
  -- the way goes by, not the last)
  if a.type == "fp" then x.xp = QS.QuestXP(st.level, st.level) * 0.4 end
  for _, g in ipairs(a.type == "complete" and a.parts or {}) do
    local m = S.meta(g.id)
    for _, li in ipairs(m and g.lines or {}) do if m.lines[li] then x.xp = x.xp + P.LineKills(m.lines[li], st.level, 1) end end
  end
  acts[x.n] = x
end

-- the action again, for where you are now: the nearest giver / spot / hand-in from here
function O.Action(st, x)
  local S = P.sim
  local a = copy(x.a)
  a.back, a.viaHearth = nil, nil
  local p = a.point
  if a.type == "accept" then
    if a.item then a.point, a.t = st.pos, 5 return a end
    p = D.Nearest(st.pos, S.meta(a.id).givers) or p
  elseif a.type == "turnin" then p = D.Nearest(st.pos, S.meta(a.id).enders) or p
  elseif a.type == "complete" and a.parts and a.parts[1] and not a.unknown then
    local g = a.parts[1]
    p = S.nearestIn(st.pos, S.meta(g.id), g.lines) or p
  end
  a.point = p
  local walk = p and S.travel(st.pos, p, st.level) or 0
  -- (inside the dungeon you're in: its spots are the entrance's)
  if p and p.dungeon and st.inDungeon and P.SameDungeon(p.dungeon, st.inDungeon) and P.InWing(p, st.inWing) then walk = math.min(walk, 30) end
  a.t = walk + x.work
  if a.type == "accept" then a.here = walk * S.speed(st.level) <= 30 end
  if a.type == "complete" then
    a.inArea = p and st.pos and p.i == st.pos.i and D.Dist(st.pos, p) <= 150 or nil
    -- (a quest whose other part is done by now)
    local g = a.parts and a.parts[1]
    local open = g and st.open[g.id]
    if a.partial and open then
      local n = 0
      for _ in pairs(open) do n = n + 1 end
      a.partial = #g.lines < n
    end
  end
  return a
end

-- ------------------------------------------------------------------ what has to come before what
-- a step nothing is moved across: dungeons (a run, what's inside, what's fetched for it), objectives with no known place
local function fixed(x)
  local a = x.a
  if x.frozen or not a.point or a.unknown or a.type == "prep" or a.point.dungeon then return true end
  if a.type == "task" and Q.char.xmode then return true end
  for _, g in ipairs(a.parts or {}) do
    local m = P.sim.meta(g.id)
    if m and m.dungeon then return true end
  end
  return false
end
-- how early it has to be: your own pick (focus, "do this next"), the rest, "skip for now"
local function rank(a)
  local r = a.tier or 1                      -- (tier: a class quest you said yes to, and the one before it: ClassPick.lua)
  for _, id in ipairs(a.bundle or { a.id or (a.node and ("fp" .. a.node.id)) }) do
    if P.prefer[id] or (P.focusSet and P.focusSet[id]) then return 0 end
    if P.later[id] then r = 2 end
  end
  return r
end
-- need[j][i]: i has to be before j (both numbers in the picked order; only pairs that way round)
local function needs(acts)
  local need = {}
  for j = 1, #acts do need[j] = {} end
  local got, did, S = {}, {}, P.sim             -- quest -> its pick-up / its objectives' steps
  local st0 = S.state()
  local firm = P.areaFocus and P.zoneHold and P.zoneHold < 0.2
  local turned = {}
  -- (lowest level first: a quest is never done before one of the same zone that is two levels lower, however much shorter that is)
  local low = P.LowFirst()
  for j, x in ipairs(acts) do
    x.lvl = low and x.a.type == "complete" and not x.a.unknown and P.LevelOf(x.a) or nil
    x.map = x.lvl and x.a.point and P.AreaOf(x.a.point) or nil
    local a, n = x.a, need[j]
    x.rank = rank(a)
    x.out = firm and a.type ~= "fp" and a.point and (P.AreaOf(a.point) or P.areaFocus) ~= P.areaFocus or false
    for i = 1, j - 1 do
      local y = acts[i]
      if y.rank ~= x.rank or (y.out ~= x.out and x.out) then n[i] = true end
      if a.type == "task" and y.a.type == "task" then n[i] = true end
      if y.a.soon then n[i] = true end           -- ("When I'm near": taken as you pass, ClassPick.lua)
      if x.lvl and y.lvl and y.lvl <= x.lvl - 2 and y.map == x.map then n[i] = true end
    end
    if a.type == "complete" then
      for _, g in ipairs(a.parts or {}) do
        if got[g.id] then n[got[g.id]] = true end
        -- (what it needs you to bring: got first)
        for i = 1, j - 1 do local b = acts[i].a; if b.type == "task" and b.task.bring == g.id then n[i] = true end end
        -- (parts of one quest: some wait for others - in the picked order)
        for _, i in ipairs(did[g.id] or {}) do n[i] = true end
      end
      for _, g in ipairs(a.parts or {}) do did[g.id] = did[g.id] or {}; table.insert(did[g.id], j) end
    elseif a.type == "turnin" then
      if got[a.id] then n[got[a.id]] = true end
      for _, i in ipairs(did[a.id] or {}) do n[i] = true end
      turned[#turned + 1] = j
    elseif a.type == "accept" then
      got[a.id] = j
      if not QS:Available(a.id, st0) then
        -- which hand-ins opened it: without one of them it isn't there yet
        local found
        local st = { done = setmetatable({}, { __index = QS.done }), log = {}, level = x.level, blocked = st0.blocked, tasks = {}, count = 0 }
        for _, i in ipairs(turned) do st.done[acts[i].a.id] = true end
        for q, i in pairs(got) do if i < j and not st.done[q] then st.log[q] = "obj" end end
        for q in pairs(QS.log) do if not rawget(st.done, q) then st.log[q] = "obj" end end
        if QS:Available(a.id, st) then
          for _, i in ipairs(turned) do
            local q = acts[i].a.id
            st.done[q] = nil
            if not QS:Available(a.id, st) then n[i] = true; found = true end
            st.done[q] = true
          end
        end
        -- (a level you reach on the way, or something else: after all that came before)
        if not found then for i = 1, j - 1 do n[i] = true end end
      end
    end
  end
  return need
end

-- ------------------------------------------------------------------ the shortest way through them
-- steps the author tied together ("this right after that") move as one
local function chunks(acts, from, to)
  local out = {}
  for k = from, to do
    local prev = out[#out]
    local last = prev and acts[prev[#prev]]
    if last and P.Hint and P.Hint(P.ActionKey(last.a)) == P.ActionKey(acts[k].a) then prev[#prev + 1] = k
    else out[#out + 1] = { k } end
  end
  return out
end
-- acts[from..to] in a better order, from `start` on to `goal` (nil: it can end anywhere) -> list of numbers, seconds saved
local function improve(acts, need, from, to, start, goal, lv, stick, all)
  local travel = P.sim.travel
  local c = chunks(acts, from, to)
  local n = #c
  if n < 2 then return nil end
  local memo, asked = {}, 0
  -- (0 = where you start, n + 1 = where it goes on)
  local function leg(i, j)
    local k = i * 128 + j
    local v = memo[k]
    if v then return v end
    if j == n + 1 and not goal then memo[k] = 0 return 0 end
    -- (where you are isn't always known: a loading screen, some places inside)
    local a = start
    if i > 0 then a = acts[c[i][#c[i]]].at end
    local b = j == n + 1 and goal or acts[c[j][1]].at
    v = travel(a, b, lv)
    if i == 0 and j <= n and stick and stick[P.ActionKey(acts[c[j][1]].a)] then v = v - O.STICK end
    memo[k] = v
    asked = asked + 1
    if asked % 32 == 0 then yield() end
    return v
  end
  local before = {}                              -- before[i][j]: chunk i has to be before chunk j
  for i = 1, n do before[i] = {} end
  for j = 1, n do
    for _, b in ipairs(c[j]) do
      for i = 1, j - 1 do for _, a in ipairs(c[i]) do if need[b][a] then before[i][j] = true end end end
    end
  end
  local o = {}
  for i = 0, n + 1 do o[i] = i end
  local gain = 0
  local late = O.LATE / math.max(1, all)
  local work, xp = {}, {}
  for i = 1, n do
    work[i], xp[i] = 0, 0
    for q, k in ipairs(c[i]) do
      work[i], xp[i] = work[i] + acts[k].work, xp[i] + acts[k].xp
      if q > 1 then work[i] = work[i] + travel(acts[c[i][q - 1]].at, acts[k].at, lv) end
    end
  end
  local T, X = {}, {}                            -- when each is done, and the XP up to it
  local function clock()
    T[0], X[0] = 0, 0
    for u = 1, n do T[u] = T[u - 1] + leg(o[u - 1], o[u]) + work[o[u]]; X[u] = X[u - 1] + xp[o[u]] end
  end
  -- the best move of a piece that starts at place i: to another place, turned round if nothing in it has to stay in order
  local bg, bl, bk, brev
  local function from_(i)
    bg, bl, bk, brev = 0.5, nil, nil, nil
    local turn, rin, rfwd = true, 0, 0
    local B, A = o[i], o[i - 1]
    local lAB = leg(A, B)
    for len = 1, math.min(MAXSEG, n - i + 1) do
      local e = i + len - 1
      local E, F = o[e], o[e + 1]
      if len > 1 and turn then
        for u = i, e - 1 do if before[o[u]][E] then turn = false break end end
        if turn then rfwd = rfwd + leg(o[e - 1], E); rin = rin + leg(E, o[e - 1]) end
      end
      local flip = turn and len > 1
      local lEF = leg(E, F)
      local cut = lAB + lEF - leg(A, F)
      local dt, dx = T[e] - T[i - 1], X[e] - X[i - 1]
      if flip then
        local g = (lAB + lEF + rfwd - leg(A, E) - leg(B, F) - rin) * (1 + late * (X[n] - X[e]))
        if g > bg then bg, bl, bk, brev = g, len, i - 1, true end
      end
      -- further on, past o[k]
      -- (what it's moved past comes that much sooner, itself that much later, all after it by what's saved)
      for k = e + 1, n do
        local K, stop = o[k], false
        for u = i, e do if before[o[u]][K] then stop = true break end end
        if stop then break end
        local Y = o[k + 1]
        local w = late * ((X[k] - X[e]) * dt - dx * (T[k] - T[e]))
        local af, base = 1 + late * (X[n] - X[k]), cut + leg(K, Y)
        local g = (base - leg(K, B) - leg(E, Y)) * af + w
        if g > bg then bg, bl, bk, brev = g, len, k, false end
        if flip then
          g = (base + rfwd - rin - leg(K, E) - leg(B, Y)) * af + w
          if g > bg then bg, bl, bk, brev = g, len, k, true end
        end
      end
      -- earlier, in front of o[k + 1]
      local af = 1 + late * (X[n] - X[e])
      for k = i - 2, 0, -1 do
        local Y, stop = o[k + 1], false
        for u = i, e do if before[Y][o[u]] then stop = true break end end
        if stop then break end
        local K = o[k]
        local w = late * (dx * (T[i - 1] - T[k]) - (X[i - 1] - X[k]) * dt)
        local base = cut + leg(K, Y)
        local g = (base - leg(K, B) - leg(E, Y)) * af + w
        if g > bg then bg, bl, bk, brev = g, len, k, false end
        if flip then
          g = (base + rfwd - rin - leg(K, E) - leg(B, Y)) * af + w
          if g > bg then bg, bl, bk, brev = g, len, k, true end
        end
      end
    end
    return bl ~= nil
  end
  local function move(i)
    local seg = {}
    for u = i, i + bl - 1 do if brev then table.insert(seg, 1, o[u]) else seg[#seg + 1] = o[u] end end
    local new, k = { [0] = 0 }, 0
    local function put() for _, v in ipairs(seg) do k = k + 1; new[k] = v end end
    if bk == 0 then put() end
    for u = 1, n do
      if u < i or u > i + bl - 1 then k = k + 1; new[k] = o[u] end
      if u == bk and bk > 0 then put() end
    end
    new[n + 1] = n + 1
    o = new
    gain = gain + bg
    clock()
  end
  clock()
  for _ = 1, 8 do
    local any = false
    for i = 1, n do
      yield()
      if from_(i) then move(i); any = true end
    end
    if not any then break end
  end
  if gain <= 0 then return nil end
  local out = {}
  for i = 1, n do for _, k in ipairs(c[o[i]]) do out[#out + 1] = k end end
  return out, gain
end

-- ------------------------------------------------------------------ played through
-- objectives next to each other in the new order and in one place: one trip (as the planner bundles them)
local function bundle(list)
  local out = {}
  for _, x in ipairs(list) do
    local y = out[#out]
    local a, b = y and y.a, x.a
    local close = false
    if y and a.type == "complete" and b.type == "complete" and not fixed(x) and not fixed(y) then
      for _, g in ipairs(a.parts) do
        for _, h in ipairs(b.parts) do
          if g.id == h.id then close = false; break end
          if g.centre.i == h.centre.i and D.Dist(g.centre, h.centre) <= BUNDLE and not g.buy == not h.buy then close = true end
        end
      end
      for _, g in ipairs(a.parts) do for _, h in ipairs(b.parts) do if g.id == h.id then close = false end end end
    end
    if close then
      local m = copy(a)
      m.parts, m.bundle, m.together = copy(a.parts), copy(a.bundle or { a.id }), copy(a.together or {})
      for _, h in ipairs(b.parts) do m.parts[#m.parts + 1] = h; m.together[h.id] = m.together[h.id] or "near" end
      for _, id in ipairs(b.bundle or { b.id }) do m.bundle[#m.bundle + 1] = id end
      out[#out] = { a = m, alt = y.alt, n = y.n, work = math.max(y.work, x.work) + 0.6 * math.min(y.work, x.work), xp = y.xp + x.xp, at = y.at, was = { y, x } }
    else out[#out + 1] = x end
  end
  return out
end
-- the time it takes from your state now; nil + the step that can't be done there
-- (via: the hearth first - when it's ready and that's quicker at all)
local function play(list, hs, via1)
  local S = P.sim
  local st, t, sum, all, boats = S.state(), 0, 0, 0, 0
  local HT = Q.Flight and Q.Flight.HEARTH_T or 25
  local ready = hs and Q.Flight:HearthCooldown()
  for _, x in ipairs(list) do
    yield()
    local a = x.a
    if a.type == "accept" then
      if st.log[a.id] or st.count >= QS.MaxLog() or not QS:Available(a.id, st) then return nil, x end
    elseif a.type == "turnin" then
      if st.log[a.id] ~= "ready" then return nil, x end
    elseif a.type == "complete" and not a.unknown then
      for _, g in ipairs(a.parts or {}) do
        if st.log[g.id] ~= "obj" then return nil, x end
        for _, li in ipairs(g.lines) do if not (st.open[g.id] and st.open[g.id][li]) then return nil, x end end
      end
    end
    local b = O.Action(st, x)
    if hs and ready and t >= ready and b.point and st.pos and D.Dist(st.pos, hs) > 150 then
      local via = HT + S.travel(hs, b.point, st.level)
      local walk = b.t - x.work
      if via < walk - 90 or (via1 and x == list[1] and via < walk) then b.t = via + x.work; hs = nil end
    end
    t = t + b.t
    sum, all = sum + t * x.xp, all + x.xp
    if b.point and st.pos and b.point.i ~= st.pos.i then boats = boats + 1 end
    S.apply(st, b)
  end
  return t + O.LATE * sum / math.max(1, all), nil, t, boats
end
O.Play = play

-- ------------------------------------------------------------------ flight paths on the way
-- A flight path on the route is taken the first time the way goes by it (user: "grab the flight path on the way to do the
-- quest"), not on some later pass: it only has to be got once, and it serves everything after it.
O.PASS = 15              -- seconds out of the way at most
-- A finished quest the same: handed in the first time the way goes by its NPC, never carried past it to a later visit (Deathknell: The Mindless
-- Ones, done, was put behind three more quests of the same two NPCs. User 2026-12-26: "it skipped the hand in step for the mindless ones")
O.HAND = 8
local function passing(list)
  local S = P.sim
  local st0 = S.state()
  local pos, lv = st0.pos, Q.player.level
  local out
  local moved = 0
  for u = 2, #list do
    local x = (out or list)[u]
    local hand = x.a.type == "turnin"
    -- (one the author tied to the step before or after it stays there)
    local tied = hand and P.Hint and (P.Hint(P.ActionKey((out or list)[u - 1].a)) == P.ActionKey(x.a) or (out or list)[u + 1] and P.Hint(P.ActionKey(x.a)) == P.ActionKey((out or list)[u + 1].a))
    if (x.a.type == "fp" or hand and not tied) and x.a.point and not fixed(x) then
      local l = out or list
      local r = rank(x.a)
      -- (a hand-in: once its quest is taken and done)
      local first = 1
      if hand then
        for k = u - 1, 1, -1 do
          local b, mine = l[k].a, l[k].a.id == x.a.id
          for _, g in ipairs(b.parts or {}) do if g.id == x.a.id then mine = true end end
          if mine then first = k + 1 break end
        end
      end
      for k = first, u - 1 do
        yield()
        local from, to = pos, l[k].at
        if k > 1 then from = l[k - 1].at end
        -- (several NPCs take it: the one it would really go to from there, as O.Action picks him)
        local spot = x.at
        if hand and from then spot = D.Nearest(from, S.meta(x.a.id).enders) or spot end
        -- (never out of a dungeon you're in, or between the steps of a run)
        local inside
        if k == 1 then inside = st0.inDungeon else inside = fixed(l[k - 1]) and fixed(l[k]) end
        if from and to and not inside and rank(l[k].a) >= r
          and not (P.Hint and k > 1 and P.Hint(P.ActionKey(l[k - 1].a)) == P.ActionKey(l[k].a))
          and S.travel(from, spot, lv) + S.travel(spot, to, lv) - S.travel(from, to, lv) <= (hand and O.HAND or O.PASS) then
          if not out then out = {}; for i, y in ipairs(list) do out[i] = y end end
          table.remove(out, u)
          if hand then local y = copy(x); y.at = spot; x = y; moved = moved + 1 end
          table.insert(out, k, x)
          break
        end
      end
    end
  end
  return out, moved
end

-- ------------------------------------------------------------------ the better order, or nil
local function freeze(x)
  x.frozen = true
  for _, y in ipairs(x.was or {}) do freeze(y) end
end
local function whole(acts, hs)
  local S = P.sim
  local old, all = {}, 0
  for k, x in ipairs(acts) do old[k] = x; all = all + x.xp end
  local t0, bad0, s0, b0 = play(old, hs)
  -- (picked by rules this doesn't know: left alone from there on)
  if not t0 then
    for k, x in ipairs(acts) do if k >= bad0.n then x.frozen, x.cut = true, true end end
    while #old >= bad0.n do table.remove(old) end
    t0, bad0, s0, b0 = play(old, hs)
    if not t0 then return nil end
  end
  local pos = S.state().pos
  local lv = Q.player.level
  local best, bt, bs, btry
  -- (another step you stand right at and can do now counts the same: going on past it would mean coming back)
  local key = P.stickKey and { [P.stickKey] = true } or nil
  if key and pos then
    local st1, need1 = S.state(), needs(acts)
    for j, x in ipairs(acts) do
      if x.a.type ~= "fp" and not key[P.ActionKey(x.a)] and not fixed(x) and not next(need1[j])
        and S.travel(pos, O.Action(st1, x).point, lv) <= 10 then key[P.ActionKey(x.a)] = true end
    end
  end
  local function held(list, t) return key and list[1] and key[P.ActionKey(list[1].a)] and t - O.STICK or t end
  t0 = held(old, t0)
  -- in order from where you are; and from your inn, when the hearth is ready (it has to be a good minute better)
  local home = hs and pos and Q.Flight:HearthCooldown() == 0 and not S.state().inDungeon and D.Dist(pos, hs) > 150
  for way = 1, home and 2 or 1 do
    local start0 = way == 2 and hs or pos
    local stick = way == 1 and key or nil
    for try = 1, O.TRIES do
      local need = needs(acts)
      local list, from, start, moved = {}, 1, start0, way == 2
      local n = #acts
      local k = 1
      while k <= n + 1 do
        local x = acts[k]
        if not x or fixed(x) then
          if k > from then
            local goal = x and x.at or nil
            local got = improve(acts, need, from, k - 1, start, goal, lv, from == 1 and stick or nil, all)
            if got then moved = true end
            for u = from, k - 1 do list[#list + 1] = acts[got and got[u - from + 1] or u] end
            start = list[#list].at or start
          end
          if x then list[#list + 1] = x; start = x.at or start end
          from = k + 1
        end
        k = k + 1
      end
      if not moved then break end
      -- (the part with a rule of its own isn't timed, it's the same in both)
      local cut = {}
      for _, x in ipairs(list) do if not x.cut then cut[#cut + 1] = x end end
      local new = bundle(cut)
      local t1, bad, s1, b1 = play(new, hs, way == 2)
      if t1 then
        t1 = held(new, t1)
        if t1 <= t0 - O.MIN and s1 + O.BOAT * math.max(0, b1 - b0) <= s0 + O.LONGER and (not bt or t1 <= bt - 90) then
          best, bt, bs, btry = #cut == #list and new or bundle(list), t1, s1, try
          best.via = way == 2 or nil
        end
        break
      end
      -- something else has to come first or later than thought: it stays where it was picked
      freeze(bad)
    end
  end
  if not best then return nil end
  O.last = { old = s0, new = bs, n = #old, try = btry, via = best.via }
  best.saved = s0 - bs                       -- (the first step that comes at another time than it was picked for says so)
  return best
end
function O.Best(acts, hs)
  O.last = nil
  if O.off or #acts < 2 then return nil end
  local list = whole(acts, hs)
  local way, moved = passing(list or acts)
  -- (the end of a route can hold steps nothing here can play through: they aren't timed, the same in both)
  local function known(l) local o = {}; for _, x in ipairs(l) do if not x.cut then o[#o + 1] = x end end return o end
  local via = list and list.via
  if not way then return list end
  local ok, _, t1 = play(known(way), hs, via)
  if ok and moved > 0 then
    local ok0, _, t0 = play(known(list or acts), hs, via)
    if ok0 and t1 > t0 + moved * O.HAND + 5 then ok = nil end
  end
  if ok then way.saved, way.via = list and list.saved, via; list = way end
  return list
end
