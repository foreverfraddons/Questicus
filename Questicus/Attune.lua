-- What opens dungeons and raids in WoW: Forever: attunements and keys (user 2026-12-22: "We need an attunement tabs, for all
-- dungeon and raid related attunement in forever (keys, Onyxia Attunement etc etc) Look to the addon Attune"). The quest
-- chains come from ForeverDB: from the last quest back through everything it needs, so a chain that changes there changes
-- here. Steps without a quest (a key a boss drops) are written by hand. The page: HubPages3.lua.
local Q = Questicus
local D = Q.Data
local QS = Q.Quests
local AT = {}
Q.Attune = AT
local min = math.min

-- goal = the last quest (per side); item = what you get (in your bags or bank: done); area = the place (ForeverDB's dungeon);
-- per = "you" (everybody needs his own) / "group" (one is enough) - said: its text says so already; open = false: the place isn't open yet;
-- zone = the place in the game's own list of areas (its name in your language);
-- pre = steps by hand before the quests: { key, title, text, item (having it = done), icon item, area / npc to go to; boss / named: the game's own name }
AT.LIST = {
  { key = "ony", said = true, zone = 2159, raid = true, name = "Onyxia's Lair", what = "Drakefire Amulet", goal = { A = 6502, H = 6602 }, item = 16309, per = "you", size = 40, lv = 60, icon = 16309,
    text = "Everybody needs his own amulet in his bags to get in; it doesn't have to be worn. The way leads through Blackrock Depths (Alliance) and Blackrock Spire." },
  { key = "bd", zone = 16871, raid = true, name = "Barrow Deeps", what = "Brooch of the Wardens", goal = { A = 96266, H = 96266 }, item = 277136, per = "group", size = 10, lv = 60, icon = 277136,
    text = "The raid is open to everybody at level 60. Only its deepest part, the Vord'anaar Prison, is behind a door that the brooch opens.",
    pre = { { key = "frag", title = "The brooch's fragments", text = "The first five bosses of the Barrow Deeps each drop one. Putting it together also asks for reputation with The Watchers.", icon = 277136, area = 16871 } } },
  { key = "hyjal", zone = 3606, raid = true, name = "Hyjal Summit", what = "No attunement", per = "you", size = 20, lv = 60, free = true,
    text = "No attunement and no key: be level 60 and go in." },
  { key = "mc", zone = 2717, raid = true, name = "Molten Core", what = "Attunement to the Core", goal = { A = 7848, H = 7848 }, per = "you", size = 40, lv = 60, open = false,
    text = "Molten Core isn't open in WoW: Forever yet. The quest is in the game's files already: a fragment from the end of Blackrock Depths, for Lothos Riftwaker in Blackrock Mountain." },
  { key = "gnomer", zone = 721, name = "Gnomeregan", what = "Workshop Key", item = 6893, area = 721, per = "group", lv = 29, icon = 6893,
    text = "Opens the back door at the Train Depot, straight to the Engineering Labs.",
    pre = { { key = "loot", title = "Electrocutioner 6000", text = "In the Launch Bay of Gnomeregan. He drops the key every time.", item = 6893, area = 721, boss = 6235 } } },
  { key = "sm", zone = 796, name = "Scarlet Monastery", what = "The Scarlet Key", item = 7146, area = 796, per = "group", lv = 34, icon = 7146,
    text = "Opens the Armory and the Cathedral.",
    pre = { { key = "loot", title = "Doan's Strongbox", text = "At the end of the Library, behind Arcanist Doan. Everybody can take one.", item = 7146, area = 796, boss = 6487 } } },
  { key = "dalaran", said = true, zone = 16544, name = "City of Dalaran", what = "Dalaran Sewer Key", goal = { A = 92458, H = 96984 }, key_quest = true, item = 277507, area = 16544, per = "group", lv = 30, icon = 277507,
    text = "One player of the group needs it. You get the key when you accept Heart of Disruption: keep that quest in your log until everybody is inside." },
  { key = "zf", zone = 1176, name = "Zul'Farrak", what = "Mallet of Zul'Farrak", item = 9240, area = 1176, per = "group", lv = 44, icon = 9240,
    text = "Rings the gong that calls Gahz'rilla, the boss in the pool. The dungeon itself is open.",
    pre = { { key = "mallet", title = "Sacred Mallet", named = true, text = "Kill Qiaga the Keeper at the Altar of Zul in the Hinterlands. He is an elite of level 50.", item = 9241, npc = 7996 },
      { key = "altar", title = "The altar on top of Jintha'Alor", text = "Use the mallet at the altar at the very top of Jintha'Alor in the Hinterlands. Many elites on the way up: bring a group.", item = 9240, npc = 7995 } } },
  { key = "mara", zone = 2100, name = "Maraudon", what = "Scepter of Celebras", goal = { A = 7046, H = 7046 }, item = 17191, area = 2100, per = "group", lv = 46, icon = 17191,
    text = "Opens a portal at the entrance to the inner part, Earth Song Falls: the short way to the last bosses." },
  { key = "brd", zone = 1584, name = "Blackrock Depths", what = "Shadowforge Key", goal = { A = 3802, H = 3802 }, item = 11000, area = 1584, per = "group", lv = 52, icon = 11000,
    text = "Opens the doors to the inner city, the short way to the last bosses. You talk to Franclorn Forgewright as a ghost: die once near the dungeon." },
  { key = "cell", zone = 1584, name = "Blackrock Depths", what = "Prison Cell Key", item = 11140, area = 1584, per = "group", lv = 52, icon = 11140,
    text = "Opens the cells of the Detention Block. The Alliance needs them for Marshal Windsor, on the way to Onyxia.",
    pre = { { key = "loot", title = "High Interrogator Gerstahn", text = "In the Detention Block of Blackrock Depths. She drops the key about two times out of three.", item = 11140, area = 1584, boss = 9018 } } },
  { key = "ubrs", said = true, name = "Upper Blackrock Spire", what = "Seal of Ascension", goal = { A = 4743, H = 4743 }, item = 12344, area = 1583, per = "group", lv = 57, icon = 12344,
    text = "One seal opens the door to the upper part for the whole group.",
    pre = { { key = "seal", title = "Unadorned Seal of Ascension", named = true, text = "Drops from the orcs, trolls and ogres of Lower Blackrock Spire. It goes to Vaelan, just inside, with three gemstones: from Highlord Omokk, War Master Voone and Overlord Wyrmthalak.", item = 12219, area = 1583 } } },
  { key = "scholo", said = true, zone = 2057, name = "Scholomance", what = "Skeleton Key", goal = { A = 5505, H = 5511 }, item = 13704, area = 2057, per = "group", lv = 55, icon = 13704,
    text = "One key opens the front door for the whole group. Rogues with enough lockpicking open it as well." },
  { key = "strat", zone = 2017, name = "Stratholme", what = "Key to the City", item = 12382, area = 2017, per = "group", lv = 55, icon = 12382,
    text = "Opens the service entrance, straight to the undead side.",
    pre = { { key = "loot", title = "Magistrate Barthilas", text = "On the undead side of Stratholme. He nearly always drops the key.", item = 12382, area = 2017, boss = 10435 } } },
  { key = "dm", zone = 2557, name = "Dire Maul", what = "Crescent Key", item = 18249, area = 2557, per = "group", lv = 55, icon = 18249,
    text = "Opens the west and north wings.",
    pre = { { key = "loot", title = "Pusillin", text = "The imp at the start of the east wing runs from you: chase him to the end and kill him.", item = 18249, area = 2557, boss = 14354 } } },
}
local function side() local f = Q.player.faction; return (f == "H" or f == "Horde") and "H" or "A" end
AT.Side = side

local function have(item) return item ~= nil and Q.GearGuide.Have(item) end
-- the quests a quest needs, itself included, whatever is done already: { [id] = { parent ids } }. Only ones your side can take.
function AT.Chain(goal)
  local set = {}
  local function add(id, depth)
    if set[id] or depth > 40 or not D:Quest(id) then return end
    local x = D:QuestExtra(id) or {}
    if not QS.Mine(id, x) then return end
    local p = {}
    set[id] = p
    for _, l in ipairs({ x[3] or {}, x[4] or {} }) do
      for _, q in ipairs(l) do
        q = math.abs(q)
        add(q, depth + 1)
        if set[q] then p[#p + 1] = q end
      end
    end
  end
  add(goal, 0)
  return set
end
-- of quests of which one is enough: the one you did, have, can get (the same choice as the route's, P.NeedChain), else the first there is
local function oneOf(l)
  for _, t in ipairs({ QS.done, QS.log or {} }) do for _, q in ipairs(l) do if t[math.abs(q)] then return math.abs(q) end end end
  local q1 = QS.OneOf(l)
  if q1 then return q1 end
  for _, q in ipairs(l) do
    q = math.abs(q)
    if D:Quest(q) and QS.Mine(q) then return q end
  end
end
-- what quest `id` waits for that isn't a quest: an item that starts it or opens its spot, a reputation; { steps }, nil: nothing
local function wants(id, after)
  if QS.done[id] or QS.log and QS.log[id] then return nil end
  local out = {}
  local function item(it, text)
    local s = { key = "item:" .. it, item = it, named = true, title = (D:Item(it) or {})[1] or "?", text = text }
    for _, src in ipairs(D:ItemSources(it, 8) or {}) do
      s.from = s.from or D:Name(src.key)
      if #D:Points(src.key) > 0 then s.keys = s.keys or {}; s.keys[#s.keys + 1] = src.key end
    end
    if not s.keys then s.lost = true end
    -- (nobody knows a source, and another quest comes before: that one gives it, as far as anybody can say)
    if s.lost and not s.from and after then return end
    out[#out + 1] = s
  end
  local it = AT.StartItem(id)
  if it then item(it, Q.Planner.InsideStart(id) and "The quest can't be taken without it." or "This item starts the quest. How often it turns up isn't known.") end
  local info = QS:Info(id)
  for _, k in ipairs(info and QS.KeyItems(id) or {}) do if not have(k) then item(k, "The quest can't be taken without it.") end end
  local x = info and info.x or {}
  local FM = Q.Farm
  local function rep(fac, stand)
    if FM and FM.ToGo(fac, stand) > 0 then out[#out + 1] = { key = "rep:" .. fac, rep = fac, stand = stand, text = "The quest needs this reputation first." } end
  end
  if type(x[19]) == "table" and x[19][1] then
    for s = 3, 7 do if (FM.NEED[s] or 0) >= (x[19][2] or 0) then rep(x[19][1], s); break end end
  elseif type(x[15]) == "table" and x[15][1] and (x[15][2] or 0) > 0 and (FM.Standing(x[15][1]) or 9) < 3 then rep(x[15][1], 3) end
  return out[1] and out or nil
end
-- user 2026-12-25 ("needs something first"): "it should have another step before it to guide the user to getting it done ... add all the steps
-- required before it". A set of quests with every quest that comes before them (whatever kind it is), and what else they wait for:
-- the new set, { [id] = steps }, { [id] = how many there are to choose from, when one of several is enough }
function AT.Fill(set)
  local out, hands, many, reps = {}, {}, {}, {}
  for id, p in pairs(set) do local l = {}; for i, q in ipairs(p) do l[i] = q end; out[id] = l end
  local state, fill = {}, nil
  local function need(id, q, depth)
    if q == id or not D:Quest(q) or state[q] == 1 then return end
    for _, p in ipairs(out[id]) do if p == q then return end end
    out[q] = out[q] or {}
    if depth < 40 and not state[q] then fill(q, depth + 1) end
    if state[q] == 1 then return end
    table.insert(out[id], q)
  end
  fill = function(id, depth)
    state[id] = 1
    -- (first what is in the picture already, so no way leads back to where it came from)
    for _, p in ipairs({ unpack(out[id]) }) do if not state[p] and out[p] then fill(p, depth + 1) end end
    local x = D:QuestExtra(id) or {}
    for _, q in ipairs(x[4] or {}) do need(id, math.abs(q), depth) end
    local any = x[3] and QS.RealAny(id, x) or nil
    if any then
      local there = false
      for _, q in ipairs(any) do for _, p in ipairs(out[id]) do if p == math.abs(q) then there = true end end end
      local q = not there and oneOf(any)
      if q then
        need(id, q, depth)
        if #any > 1 and not QS.done[q] and not (QS.log and QS.log[q]) then many[q] = #any end
      end
    end
    local w = wants(id, #out[id] > 0)
    -- (a reputation: once, before the first quest that asks for it)
    for i = w and #w or 0, 1, -1 do
      local r = w[i].rep and w[i].key .. ":" .. w[i].stand
      if r and reps[r] then table.remove(w, i) elseif r then reps[r] = true end
    end
    hands[id] = w and w[1] and w or nil
    state[id] = 2
  end
  local ids = {}
  for id in pairs(set) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do if not state[id] then fill(id, 0) end end
  return out, hands, many
end
-- a set of quests as rows of steps, first to last: { { node, node }, { node } ... }; node = { id, kind, parents = { nodes }, depth }
-- hands: { [quest] = steps by hand right before it }
function AT.Rows(set, pre, hands)
  local node, rows, extra = {}, {}, {}
  local base = pre and #pre or 0
  local prev
  for i, s in ipairs(pre or {}) do
    local n = { kind = "hand", key = s.key, step = s, parents = prev and { prev } or {}, depth = i }
    rows[i] = { n }
    prev = n
  end
  local function make(id)
    if node[id] then return node[id] end
    local n = { kind = "quest", id = id, parents = {}, depth = base + 1 }
    node[id] = n
    for _, p in ipairs(set[id] or {}) do
      local m = make(p)
      if m.depth + 1 > n.depth then n.depth = m.depth + 1 end
      n.parents[#n.parents + 1] = m
    end
    if #n.parents == 0 and prev then n.parents[1] = prev end
    local h = hands and hands[id]
    if h then
      if n.depth < base + 2 then n.depth = base + 2 end
      for _, s in ipairs(h) do
        local m = { kind = "hand", key = s.key .. ":" .. id, step = s, parents = prev and { prev } or {}, depth = n.depth - 1 }
        extra[#extra + 1] = m
        n.parents[#n.parents + 1] = m
      end
    end
    return n
  end
  local ids = {}
  for id in pairs(set) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do make(id) end
  for _, id in ipairs(ids) do
    local n = node[id]
    rows[n.depth] = rows[n.depth] or {}
    table.insert(rows[n.depth], n)
  end
  for _, n in ipairs(extra) do
    rows[n.depth] = rows[n.depth] or {}
    table.insert(rows[n.depth], n)
  end
  return rows, node
end
-- a quest that starts with an item nobody knows where to get, and it isn't in your bags: that item
function AT.StartItem(id)
  local info = QS:Info(id)
  local it = info and info.startItem
  if type(it) == "table" then it = it[1] end
  if type(it) ~= "number" or #(info.givers or {}) > 0 or have(it) then return nil end
  -- (no chance known: from pockets you pick, say - the route has nowhere to send you for it)
  -- (one that only drops inside a dungeon: the route outside can't send you for it either. Nostro's Compendium, Dire Maul)
  if Q.Planner.InsideStart(id) then return it end
  for _, src in ipairs(D:ItemSources(it, 3) or {}) do if src.vendor or (src.chance or 0) > 0 then return nil end end
  return it
end
-- done / log (in your quest log) / now (can be taken now) / later, for every step; `all`: the whole thing is done
-- goal: the chain's last quest - of the steps you can do, one that leads there is the next one
function AT.States(rows, all, goal)
  local total, done, nxt = 0, 0, nil
  -- (from the end: a step before one that's done is done too, whatever the game says about it)
  for r = #rows, 1, -1 do
    for _, n in ipairs(rows[r] or {}) do
      if all or n.past then n.state = "done"
      elseif n.kind == "quest" then
        n.state = QS.done[n.id] and "done" or QS.log[n.id] and "log" or QS:Available(n.id) and not AT.StartItem(n.id) and "now" or "later"
      elseif n.step.rep then n.state = Q.Farm.ToGo(n.step.rep, n.step.stand) <= 0 and "done" or "later"
      else n.state = have(n.step.item) and "done" or "later" end
      if n.state ~= "later" and n.state ~= "now" then for _, p in ipairs(n.parents) do p.past = true end end
    end
  end
  -- (one of two ways to the same step: the other isn't needed any more)
  for _, row in ipairs(rows) do
    for _, n in ipairs(row) do
      if n.kind == "quest" and n.state ~= "done" then
        local x = D:QuestExtra(n.id) or {}
        for _, e in ipairs(x[5] or {}) do if QS.done[e] or QS.log[e] then n.state = "done"; n.skipped = true end end
        -- (one that only sends you to another you have already)
        if x[6] and (QS.done[x[6]] or QS.log[x[6]]) then n.state = "done"; n.skipped = true end
      end
    end
  end
  -- (what only comes after a way you didn't take isn't yours either)
  for _, row in ipairs(rows) do
    for _, n in ipairs(row) do
      if n.kind == "quest" and n.state == "later" and #n.parents > 0 then
        local other = true
        for _, p in ipairs(n.parents) do if not p.skipped then other = false end end
        if other then n.state = "done"; n.skipped = true end
      end
    end
  end
  local leads = {}
  for r = #rows, 1, -1 do
    for _, n in ipairs(rows[r]) do
      if goal and n.id == goal or not goal and r == #rows then leads[n] = true end
      if leads[n] then for _, p in ipairs(n.parents) do leads[p] = true end end
    end
  end
  local rank, nxtRow = 9, nil
  for _, row in ipairs(rows) do
    for _, n in ipairs(row) do
      total = total + 1
      if n.state == "done" then done = done + 1
      else
        local ready = true
        for _, p in ipairs(n.parents) do if p.state ~= "done" then ready = false end end
        if n.kind == "hand" and ready and not n.step.lost then n.state = "now" end
        -- (the game's own rules know nothing of one before it that the route can't take - a raid's, say)
        if n.kind == "quest" and n.state == "now" then
          for _, p in ipairs(n.parents) do if p.kind == "quest" and p.state ~= "done" and not QS:Info(p.id) then n.state = "later" end end
        end
        -- (all before it done, but not to be had yet: your level, a reputation)
        n.wait = n.state == "later" and ready or nil
        -- (one you can do now before one that waits for something)
        local k = n.state ~= "later" and (leads[n] and 1 or 2) or n.wait and 3 or 9
        -- (class quests: of two in the same place of the chain the one whose giver is nearer)
        if k < rank then nxt, rank, nxtRow = n, k, row
        elseif k == rank and k < 3 and row == nxtRow and n.kind == "quest" and nxt.kind == "quest" and n.state == "now" and nxt.state == "now"
          and (QS:Info(n.id) or {}).class and QS.GiverFar(n.id) < QS.GiverFar(nxt.id) then nxt = n end
      end
    end
  end
  return done, total, nxt
end
-- the quest that carries you on from step `n`: the chain's last one if n leads there, else the last one n does lead to
function AT.Goal(rows, n, goal)
  if not n or n.kind ~= "quest" then
    if not n then return nil end
  end
  local on, best = { [n] = true }, n.kind == "quest" and n.id or nil
  for _, row in ipairs(rows) do
    for _, m in ipairs(row) do
      for _, p in ipairs(m.parents) do if on[p] then on[m] = true end end
      if on[m] and m.kind == "quest" and m.state ~= "done" then
        -- (the route goes only as far back as it can: one that wouldn't begin with this step isn't it)
        if m ~= n and n.kind == "quest" and not (Q.Planner.NeedChain(m.id) or {})[n.id] then -- not that far
        elseif m.id == goal then return goal
        else best = m.id end
      end
    end
  end
  return best
end
-- is one of its quests what the route goes to first?
function AT.Focused(rows)
  local f = Q.char.focus
  for _, row in ipairs(rows) do for _, n in ipairs(row) do if f and n.id == f then return true end end end
  return false
end
-- fn with class quests counted, whatever the option says (the option keeps them out of the route, not out of the pages)
function AT.WithClass(fn, ...)
  local pr = Q.prefs
  if pr.classQuests then return fn(...) end
  local was, cache = pr.classQuests, QS.cache
  pr.classQuests, QS.cache = true, {}
  local out = { pcall(fn, ...) }
  pr.classQuests, QS.cache = was, cache
  if not out[1] then error(out[2], 0) end
  return unpack(out, 2, 6)
end
-- one quest by itself, with all that comes before it: its rows and the next step
function AT.Quest(id)
  local set, hands, many = AT.Fill({ [id] = {} })
  local rows = AT.Rows(set, nil, hands)
  AT.Many(rows, many)
  local _, _, nxt = AT.States(rows, false, id)
  return rows, nxt, AT.Goal(rows, nxt, id)
end
-- (quests of which one of several is enough: node.many)
function AT.Many(rows, many)
  for _, row in ipairs(many and rows or {}) do for _, n in ipairs(row) do if n.id then n.many = many[n.id] end end end
end
-- an entry of the list for you now: { e, rows, done, total, next, goal, all }
function AT.Get(e)
  -- (key_quest: the key comes with the last quest and goes with it - having it is what counts)
  local got = have(e.item)
  local goal = e.goal and e.goal[side()]
  local qdone = goal and QS.done[goal] or false
  local all = got or qdone and not e.key_quest
  if e.free then all = (Q.player.level or 1) >= (e.lv or 60) end
  local rows = {}
  local many
  if goal or e.pre then
    local set, hands = goal and AT.Chain(goal) or {}, nil
    if goal and not all then set, hands, many = AT.Fill(set) end
    rows = AT.Rows(set, e.pre, hands)
  end
  AT.Many(rows, many)
  local done, total, nxt = AT.States(rows, all and not e.key_quest, goal)
  if e.free then done, total = all and 1 or 0, 1 end
  return { e = e, rows = rows, done = done, total = total, next = nxt, goal = AT.Goal(rows, nxt, goal), all = all, got = got, qdone = qdone }
end
function AT.ByKey(key) for _, e in ipairs(AT.LIST) do if e.key == key then return e end end end

-- ------------------------------------------------------------------ your class' quests, in chains
-- (every quest only your class - or a few classes - can do, with the game's own rules for what exists in WoW: Forever;
-- the option "class quests" off keeps them out of the route, not out of this list)
local cached, cachedFor
local nowhere = {}                 -- quests left out because nobody knows where they start
-- does somebody we can find give it, or an item start it - or do you have it already?
local function begins(id, i)
  if i.startItem or QS.done[id] or QS.log and QS.log[id] then return true end
  for _, k in ipairs(i.givers or {}) do if #D:Points(k) > 0 then return true end end
  return false
end
local function gather()
  local p, pr = Q.player, Q.prefs
  local key = table.concat({ tostring(p.classID), tostring(p.race), tostring(p.faction), tostring(D.db), D.WaysKey() }, ":")
  if cached and cachedFor == key then
    local same = true
    for id in pairs(nowhere) do if QS.done[id] or QS.log and QS.log[id] then same = false end end
    if same then return cached end
  end
  local was, cache = pr.classQuests, QS.cache
  pr.classQuests, QS.cache = true, {}
  local ok, out = pcall(function()
    local set, open = {}, {}
    nowhere = {}
    for id, x in pairs(D.db.qx or {}) do
      local m = x[2]
      if type(m) == "number" and m > 0 and m % 2048 ~= 1503 and Q.HasBit(m, p.classID) then
        -- (three classes at most: a quest closed to one class only isn't a class quest)
        local n, k = 0, m
        while k > 0 do if k % 2 == 1 then n = n + 1 end k = math.floor(k / 2) end
        local i = n <= 3 and QS:Info(id)
        if i and not i.repeatable then if begins(id, i) then set[id] = i else open[id] = i end end
      elseif (m == nil or m == 0) and type(x[11]) == "number" and x[11] < 0 then
        -- (WoW: Forever's new ones - Horde paladins, Alliance shamans - carry their class only as the category)
        local i = QS:Info(id)
        if i and i.class and not i.repeatable then if begins(id, i) then set[id] = i else open[id] = i end end
      end
    end
    -- (a later step may lack a place, as long as one before it is there; a first one with none is another race's start)
    local more = true
    while more do
      more = false
      for id, i in pairs(open) do
        local ok = false
        for _, l in ipairs({ i.x[3] or {}, i.x[4] or {}, QS.prevOf and QS.prevOf[id] or {} }) do for _, q in ipairs(l) do if set[math.abs(q)] then ok = true end end end
        if ok then set[id], open[id], more = i, nil, true end
      end
    end
    nowhere = open
    return set
  end)
  pr.classQuests, QS.cache = was, cache
  if not ok then return {} end
  cached, cachedFor = out, key
  return out
end
AT.ClassQuests = gather
-- the chains: { { ids, title, min, goal, rows ... } }, lowest level first
local chains, chainsFor
function AT.ClassChains()
  local set = gather()
  if chains and chainsFor == set then return chains end
  local up = {}
  local function root(a) while up[a] ~= a do a = up[a] end return a end
  for id in pairs(set) do up[id] = id end
  local function join(a, b) if b and up[a] and up[b] then up[root(a)] = root(b) end end
  local byName = {}
  for id, i in pairs(set) do
    local x = i.x
    for _, l in ipairs({ x[3] or {}, x[4] or {}, x[5] or {} }) do for _, q in ipairs(l) do join(id, math.abs(q)) end end
    join(id, x[6]); join(id, x[7])
    -- (parts of one chain nobody has linked: the same name at the same level)
    local k = tostring(i.etitle) .. ":" .. tostring(i.min)
    if byName[k] then join(id, byName[k]) else byName[k] = id end
  end
  local by, out = {}, {}
  for id, i in pairs(set) do
    local r = root(id)
    local c = by[r]
    if not c then c = { ids = {}, set = {}, min = 99, level = 0 }; by[r] = c; out[#out + 1] = c end
    c.ids[#c.ids + 1] = id
    c.min = min(c.min, i.min or 1)
  end
  for _, c in ipairs(out) do
    table.sort(c.ids)
    local mine = {}
    for _, id in ipairs(c.ids) do mine[id] = true end
    for _, id in ipairs(c.ids) do
      local x, p, seen = set[id].x, {}, {}
      for _, l in ipairs({ x[3] or {}, x[4] or {}, x[20] or {} }) do for _, q in ipairs(l) do q = math.abs(q); if mine[q] and not seen[q] and q ~= id then seen[q] = true; p[#p + 1] = q end end end
      c.set[id] = p
    end
    -- (no circles: the drawing goes from first to last)
    local state = {}
    local function walk(id)
      state[id] = 1
      local p = c.set[id]
      for k = #p, 1, -1 do if state[p[k]] == 1 then table.remove(p, k) elseif not state[p[k]] then walk(p[k]) end end
      state[id] = 2
    end
    for _, id in ipairs(c.ids) do if not state[id] then walk(id) end end
    local rows = AT.Rows(c.set)
    local last = rows[#rows]
    c.goal = last[#last].id
    c.title = set[c.goal].title
    c.first = rows[1][1].id
    c.info = set
  end
  table.sort(out, function(a, b) if a.min ~= b.min then return a.min < b.min end return a.first < b.first end)
  chains, chainsFor = out, set
  return out
end
-- (mine, mineDone: the class' own quests of it; the other steps come before them: node.lead)
function AT.GetChain(c)
  local open = false
  for id in pairs(c.set) do if not QS.done[id] then open = true end end
  local set, hands, many = c.set, nil, nil
  if open then set, hands, many = AT.Fill(c.set) end
  local rows = AT.Rows(set, nil, hands)
  AT.Many(rows, many)
  local done, total, nxt = AT.States(rows, false, c.goal)
  local mine, mineDone, quests = 0, 0, 0
  for _, row in ipairs(rows) do for _, n in ipairs(row) do
    if n.kind == "quest" then quests = quests + 1 end
    if n.id and c.set[n.id] then mine = mine + 1; if n.state == "done" then mineDone = mineDone + 1 end else n.lead = true end
  end end
  -- (your class' part of it is over: what led there doesn't matter any more)
  local all = done == total or mineDone == mine
  return { rows = rows, done = done, total = total, next = nxt, goal = AT.Goal(rows, nxt, c.goal), all = all, mine = mine, mineDone = mineDone, quests = quests }
end
Q:On("QC_FACTION_CHANGED", function() cached, chains = nil, nil end)
