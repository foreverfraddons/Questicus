-- The whole outfit planned together (user 2026-12-23: "alot of the gear does not go for the set bonus and over values raw healing
-- power vs sustainability ... all stats need to be balance properly ... caps must be met when gearing at 60").
-- Picking the best item for each slot on its own can't see a set bonus that needs three pieces, or that five pieces with hit are two
-- too many. So: start from what you wear, from the best item of each slot and from every set, change one slot at a time while the
-- total goes up, and keep the best outfit found. Points as in Gear.lua: hit, expertise, Defense and a healer's mana up to where
-- they still help, set bonuses with the pieces for them.
local Q = Questicus
local G = Q.Gear
local GW, GS, IN = Q.GearWeights, Q.GearSets, Q.Gear.Inner
local max, min = math.max, math.min

-- an item (or a set bonus) as a few numbers: flat points, and the amounts that only count up to a point
local function vector(it, st, off, role, w, mana)
  local v = { two = it.loc == "INVTYPE_2HWEAPON", flat = 0, hit = st.HIT or 0, exp = st.EXP or 0, def = st.DEF or 0, mana = 0, id = it.id, sid = GS.Of(it.id) }
  local f = it.class and G.ArmorFactor(it, Q.player.level) or 1
  local own = mana and IN.custom(role)
  for k, x in pairs(st) do
    local wt = w[k] or 0
    if k == "HIT" or k == "EXP" then wt = 0
    elseif k == "DEF" then wt = 0
    elseif k == "MCRIT" or k == "SCRIT" then wt = (w.CRIT or 0) * IN.critShare(k, role)
    elseif k == "DPS" then
      local ranged = it.loc == "INVTYPE_RANGED" or it.loc == "INVTYPE_RANGEDRIGHT" or it.loc == "INVTYPE_THROWN"
      if it.class == 2 and it.sub == 19 then wt = w.WDPS or 0
      elseif ranged then wt = w.RDPS or 0
      elseif off then wt = w.ODPS or wt * 0.3 end
    end
    v.flat = v.flat + x * wt * f
    if mana and mana.drop[k] and not (own and own[k]) then v.mana = v.mana + x * mana[k] end
  end
  return v
end

local asked = {}
-- slots: { { inv = 1, ids = { id, ... } }, ... } - what may go in each (what you wear there may always stay). two: { ids } for the main hand
-- when it's a two-hander. Returns { at = { [inv] = id }, two, total, loss(inv, id) = points the outfit loses with that item there
-- instead, loading }; nil: nothing known yet
function G.Plan(slots, two, role)
  role = role or G:Role()
  local class, level = Q.player.class, Q.player.level or 60
  local w, mana = G:Weights(role), GW.Mana(class, role, level)
  local hitCap, expCap, defCap = GW.HitCap(class, role, level), GW.ExpCap(level, role), GW.DefCap(class, role, level)
  local spare = mana and (GW.MANA_SHORT - GW.MANA_SPARE) or 0
  local loading, missing = false, nil
  local function item(id, inv)
    local e = IN.wornIn(inv)
    if e and e.it.id == id then return vector(e.it, e.st, inv == 17, role, w, mana) end
    local it = G.ItemInfo(id)
    if not it then
      -- (one the game never sends doesn't hold the plan up for ever; it's in missing: when it does come, the plan is made again)
      asked[id] = asked[id] or GetTime()
      if GetTime() - asked[id] < 20 then loading = true else missing = missing or {}; missing[id] = true end
      return nil
    end
    return vector(it, IN.stats(it.link), inv == 17, role, w, mana)
  end
  -- the choices of each slot
  local pick, all = {}, {}                          -- (pick[i] = { inv, list }, all[inv][id] = vector)
  local function fill(inv, ids)
    local list, seen = {}, {}
    all[inv] = all[inv] or {}
    local e = IN.wornIn(inv)
    -- (a hunter's knives do nothing for him: as in compare)
    if e and e.it.class == 2 and e.it.sub == 16 and class == "HUNTER" then e = nil end
    local function take(id)
      if id and not seen[id] then
        seen[id] = true
        local v = item(id, inv)
        if v then list[#list + 1] = v; all[inv][id] = v end
      end
    end
    if e and e.it.id then take(e.it.id) end
    for _, id in ipairs(ids) do take(id) end
    return { inv = inv, list = list, worn = e and seen[e.it.id] and all[inv][e.it.id] or nil }
  end
  for _, s in ipairs(slots) do local p = fill(s.inv, s.ids); if #p.list > 0 then pick[#pick + 1] = p end end
  local mh = IN.wornIn(16)
  local hold2 = mh and mh.it.loc == "INVTYPE_2HWEAPON"
  local twoPick = two and fill(16, two) or nil
  if twoPick then
    -- (only two-handers here, and none of them among the one-handers)
    local keep = {}
    for _, v in ipairs(twoPick.list) do if v ~= twoPick.worn or hold2 then keep[#keep + 1] = v end end
    twoPick.list = keep
    if not hold2 then twoPick.worn = nil end
  end
  for _, p in ipairs(pick) do
    if p.inv == 16 and hold2 then
      local keep = {}
      for _, v in ipairs(p.list) do if v ~= p.worn then keep[#keep + 1] = v end end
      p.list, p.worn = keep, nil
    end
  end
  -- the bonuses of a set as vectors
  local bonus = {}
  local function bonusOf(sid)
    if not bonus[sid] then
      local t = {}
      for i, b in ipairs(GS.SETS[sid][4]) do t[i] = { b[1], vector({}, b[2], false, role, w, mana) } end
      bonus[sid] = t
    end
    return bonus[sid]
  end
  local HIT, HITOVER, EXP, DEF = w.HIT or 0, w.HITOVER or 0, w.EXP or 0, w.DEF or 0
  local DEFOVER = defCap and w.DEFOVER and min(w.DEFOVER, DEF) or DEF
  local n = {}
  local function total(use)
    local flat, hit, exp, def, m = 0, 0, 0, 0, 0
    for k in pairs(n) do n[k] = nil end
    for _, v in pairs(use) do
      flat, hit, exp, def, m = flat + v.flat, hit + v.hit, exp + v.exp, def + v.def, m + v.mana
      if v.sid then n[v.sid] = (n[v.sid] or 0) + 1 end
    end
    for sid, c in pairs(n) do
      if c > 1 then
        for _, b in ipairs(bonusOf(sid)) do
          if b[1] <= c then local v = b[2]; flat, hit, exp, def, m = flat + v.flat, hit + v.hit, exp + v.exp, def + v.def, m + v.mana end
        end
      end
    end
    local t = flat + min(hit, hitCap) * HIT + max(0, hit - hitCap) * HITOVER + min(exp, expCap) * EXP
    t = t + (defCap and min(def, defCap) * DEF + max(0, def - defCap) * DEFOVER or def * DEF)
    if mana then t = t - max(0, m - mana.goal) * spare end
    return t
  end
  -- one way to fight (one-handers, or a two-hander): the best outfit
  local PAIR = { [11] = 12, [12] = 11, [13] = 14, [14] = 13, [16] = 17, [17] = 16 }
  local function solve(list)
    local function free(use, inv, v) local o = PAIR[inv] and use[PAIR[inv]]; return not (o and o.id == v.id) end
    local function climb(use)
      local best = total(use)
      for _ = 1, 8 do
        local moved = false
        for _, p in ipairs(list) do
          local was, top = use[p.inv], use[p.inv]
          for _, v in ipairs(p.list) do
            if v ~= was and free(use, p.inv, v) then
              use[p.inv] = v
              local t = total(use)
              if t > best + 1e-6 then best, top, moved = t, v, true end
            end
          end
          use[p.inv] = top
        end
        if not moved then break end
      end
      return use, best
    end
    local function copy(t) local o = {} for k, v in pairs(t) do o[k] = v end return o end
    -- from what you wear; from nothing (each slot's best on its own)
    local start = {}
    for _, p in ipairs(list) do start[p.inv] = p.worn end
    local use, best = climb(start)
    local u, t = climb({})
    if t > best + 1e-6 then use, best = u, t end
    -- from every set: its pieces put on where they cost least, for each of its bonuses
    local sets = {}
    for _, p in ipairs(list) do
      for _, v in ipairs(p.list) do if v.sid then sets[v.sid] = sets[v.sid] or {}; sets[v.sid][p.inv] = sets[v.sid][p.inv] or v end end
    end
    local order = {}
    for sid in pairs(sets) do order[#order + 1] = sid end
    table.sort(order)
    for _ = 1, 3 do
      local better = false
      for _, sid in ipairs(order) do
        local cost = {}
        for inv, v in pairs(sets[sid]) do
          local o = use[inv]
          if o and o.sid == sid then cost[#cost + 1] = { -1e9, inv, o }
          elseif free(use, inv, v) then cost[#cost + 1] = { (o and o.flat or 0) - v.flat, inv, v } end
        end
        table.sort(cost, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
        for _, b in ipairs(GS.SETS[sid][4]) do
          if b[1] <= #cost then
            local try = copy(use)
            for i = 1, b[1] do try[cost[i][2]] = cost[i][3] end
            local u1, t1 = climb(try)
            if t1 > best + 1e-6 then use, best, better = u1, t1, true end
          end
        end
      end
      if not better then break end
    end
    return use, best
  end
  local use, best = nil, nil
  if #pick > 0 then
    local hands = false
    for _, p in ipairs(pick) do hands = hands or p.inv == 16 and #p.list > 0 end
    if hands or not twoPick then use, best = solve(pick) end
  end
  local isTwo = false
  if twoPick and #twoPick.list > 0 then
    local list = { twoPick }
    for _, p in ipairs(pick) do if p.inv ~= 16 and p.inv ~= 17 then list[#list + 1] = p end end
    local u, t = solve(list)
    if not best or t > best + 1e-6 then use, best, isTwo = u, t, true end
  end
  if not use then return nil, loading end
  local at, sets = {}, {}
  for inv, v in pairs(use) do at[inv] = v.id; if v.sid then sets[v.sid] = (sets[v.sid] or 0) + 1 end end
  return { at = at, missing = missing, two = isTwo, total = best, sets = sets, loading = loading, points = function(inv) return use[inv] and use[inv].flat or 0 end,
    -- (id nil: the slot empty. A two-hander in the main hand leaves the other one empty. off: what is in the off hand with it)
    loss = function(inv, id, off)
      local was, was17 = use[inv], use[17]
      local function get(i, n) return n and (all[i] and all[i][n] or item(n, i)) or nil end
      local v = get(inv, id)
      use[inv] = v
      if inv == 16 and v and v.two then use[17] = nil elseif off ~= nil then use[17] = get(17, off or nil) end
      local t = total(use)
      use[17] = was17
      use[inv] = was
      return best - t
    end }, loading
end
