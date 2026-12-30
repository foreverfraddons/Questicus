-- The talent planner (user 2026-12-29: "We need to build a talent planner into the character page"; the design TalentMix and the window TalentDue,
-- 2026-12-30: "Include the levelup window but make it option for users and yes build that I like it"): the trees of every class, a build to follow
-- point by point from where you are, builds brought in from Wowhead or another player, and - after a level - a small window that asks whether to put
-- the point in. Nothing is learned without a click of yours. The page: HubTalents.lua; the window: TalentDue.lua; the builds: TalentData.lua.
-- A talent is known by two characters: its tree (A, B, C) and its place there (0-9, a-k: row by row, left to right).
local Q = Questicus
local L = Q.L
local D = Q.Data
local TD = Q.TalentData
local TL = {}
Q.Talents = TL
local min, max, floor = math.min, math.max, math.floor
local ABC, PLACE = { "A", "B", "C" }, "0123456789abcdefghijk"
TL.POINTS = 51                          -- one a level from 10 on
TL.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local MASK = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local function num(v) if v == nil or Q.Secret(v) then return nil end return tonumber(v) end

-- ------------------------------------------------------------------ the trees, from ForeverDB
-- { { tab, name, icon, list = { { key, id, row, col, max, ranks = spells, pre = the key it needs }, ... } } x 3, by = { [key] = talent }, node = { [id] = key } };
-- nil while ForeverDB is too old to know Forever's own talents
local trees = {}
function TL.Tree(class)
  if trees[class] then return trees[class] end
  local db, tabs = D.db, D.db and D.db.ttab
  if type(tabs) ~= "table" or type(db.talent) ~= "table" or not MASK[class] then return nil end
  local out = { by = {}, node = {} }
  for tab, t in pairs(tabs) do
    if type(t) == "table" and t.cls == MASK[class] and type(t.order) == "number" then out[t.order + 1] = { tab = tab, name = t.n, icon = t.icon, list = {} } end
  end
  if #out ~= 3 then return nil end
  local at = {}
  for i, t in ipairs(out) do at[t.tab] = i end
  for id, t in pairs(db.talent) do
    local i = type(t) == "table" and at[t.tab]
    if i then
      if type(t.tier) ~= "number" or type(t.col) ~= "number" or type(t.ranks) ~= "table" or #t.ranks < 1 then return nil end
      table.insert(out[i].list, { id = id, row = t.tier, col = t.col, max = #t.ranks, ranks = t.ranks, need = type(t.pre) == "table" and t.pre[1] or nil })
    end
  end
  for i, t in ipairs(out) do
    if #t.list == 0 or #t.list > #PLACE then return nil end
    table.sort(t.list, function(a, b) if a.row ~= b.row then return a.row < b.row end return a.col < b.col end)
    for k, e in ipairs(t.list) do e.key, e.tree = ABC[i] .. PLACE:sub(k, k), i; out.by[e.key], out.node[e.id] = e, e.key end
  end
  for _, e in pairs(out.by) do e.pre = e.need and out.node[e.need] or nil end
  -- (what these trees look like: a build made for others is told apart by it)
  local h = 5381
  for _, t in ipairs(out) do for _, e in ipairs(t.list) do for _, v in ipairs({ e.id, e.row, e.col, e.max, e.need or 0 }) do h = (h * 33 + v) % 1000003 end end end
  out.sign = h
  trees[class] = out
  return out
end
function TL.Forget() trees = {} end
-- the name, picture and words of a talent, as the game has them
function TL.Look(e, rank)
  local s = e.ranks[max(1, min(e.max, rank or 1))]
  local ok, n = pcall(C_Spell and C_Spell.GetSpellName or GetSpellInfo or function() end, s)
  local ok2, i = pcall(C_Spell and C_Spell.GetSpellTexture or GetSpellTexture or function() end, s)
  return ok and not Q.Secret(n) and type(n) == "string" and n ~= "" and n or "...", ok2 and not Q.Secret(i) and i or nil, s
end
function TL.Words(e, rank)
  local s = e.ranks[max(1, min(e.max, rank or 1))]
  if C_Spell and C_Spell.IsSpellDataCached and C_Spell.RequestLoadSpellData then
    local ok, there = pcall(C_Spell.IsSpellDataCached, s)
    if ok and not there then pcall(C_Spell.RequestLoadSpellData, s) end
  end
  local ok, d = pcall(C_Spell and C_Spell.GetSpellDescription or GetSpellDescription or function() end, s)
  return ok and not Q.Secret(d) and type(d) == "string" and d ~= "" and d or nil
end
function TL.TreeName(t) return t.name and L[t.name] or "?" end

-- ------------------------------------------------------------------ the rules of the game
function TL.Parse(s) local o = {}; for i = 1, #(s or "") - 1, 2 do o[#o + 1] = s:sub(i, i + 1) end return o end
function TL.Count(order) local r = {}; for _, k in ipairs(order) do r[k] = (r[k] or 0) + 1 end return r end
function TL.Sums(r) local s = { 0, 0, 0 }; for k, n in pairs(r) do local i = k:byte() - 64; if s[i] then s[i] = s[i] + n end end return s end
function TL.Total(r) local n = 0; for _, v in pairs(r) do n = n + v end return n end
-- may one more point go in there?
function TL.Fits(tr, r, key)
  local e = tr.by[key]
  if not e or (r[key] or 0) >= e.max then return false end
  if e.row > 0 and TL.Sums(r)[e.tree] < 5 * e.row then return false end
  return not e.pre or (r[e.pre] or 0) >= tr.by[e.pre].max
end
-- an order for points that came without one: the biggest tree first, row by row. nil: these points can't be
function TL.Order(tr, pts)
  local s = TL.Sums(pts)
  local keys, r, out, all = {}, {}, {}, TL.Total(pts)
  for k in pairs(pts) do if not tr.by[k] or pts[k] > tr.by[k].max then return nil end keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    local x, y = tr.by[a].tree, tr.by[b].tree
    if x ~= y then if s[x] ~= s[y] then return s[x] > s[y] end return x < y end
    return a < b
  end)
  while #out < all do
    local got
    for _, k in ipairs(keys) do if (r[k] or 0) < pts[k] and TL.Fits(tr, r, k) then got = k; break end end
    if not got then return nil end
    r[got] = (r[got] or 0) + 1
    out[#out + 1] = got
  end
  return out
end
-- the road from the points you have (r) along an order: { { key, level = when that point comes, rank }, ... } and what no longer fits, { { key, n }, ... }.
-- What you put elsewhere stays: the plan goes on with the rest
function TL.Road(tr, order, r)
  local now, out = {}, {}
  for k, n in pairs(r) do now[k] = n end
  local spent = TL.Total(now)
  while spent < TL.POINTS do
    local seen, got = {}, nil
    for _, k in ipairs(order) do
      seen[k] = (seen[k] or 0) + 1
      if seen[k] > (now[k] or 0) and TL.Fits(tr, now, k) then got = k; break end
    end
    if not got then break end
    now[got] = (now[got] or 0) + 1
    spent = spent + 1
    out[#out + 1] = { key = got, level = spent + 9, rank = now[got] }
  end
  local lost = {}
  local want = TL.Count(order)
  for k, n in pairs(want) do if n > (now[k] or 0) then lost[#lost + 1] = { k, n - (now[k] or 0) } end end
  table.sort(lost, function(a, b) return a[1] < b[1] end)
  return out, lost
end
-- points of yours a build doesn't have
function TL.Stray(order, r) local w, n = TL.Count(order), 0; for k, v in pairs(r) do n = n + max(0, v - (w[k] or 0)) end return n end

-- ------------------------------------------------------------------ yours
local function config() local ok, c = pcall(C_ClassTalents and C_ClassTalents.GetActiveConfigID or function() end); return ok and num(c) or nil end
-- your points as { [key] = ranks }; nil while the game doesn't say
function TL.Now()
  local tr, cfg = TL.Tree(Q.player.class), config()
  if not tr or not cfg or not (C_Traits and C_Traits.GetNodeInfo) then return nil end
  local r, known = {}, false
  for id, key in pairs(tr.node) do
    local ok, i = pcall(C_Traits.GetNodeInfo, cfg, id)
    if ok and type(i) == "table" and num(i.ID) ~= 0 then
      local n = num(i.ranksPurchased)
      if n then known = true; if n > 0 then r[key] = min(n, tr.by[key].max) end end
    end
  end
  return known and r or nil
end
-- points not spent yet; nil: not known
function TL.Free()
  local cfg = config()
  if not cfg or not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeCurrencyInfo) then return nil end
  local ok, c = pcall(C_Traits.GetConfigInfo, cfg)
  local tree = ok and type(c) == "table" and type(c.treeIDs) == "table" and c.treeIDs[1]
  if not tree then return nil end
  local ok2, l = pcall(C_Traits.GetTreeCurrencyInfo, cfg, tree, false)
  return ok2 and type(l) == "table" and type(l[1]) == "table" and num(l[1].quantity) or nil
end
-- can points be put in right now? nil, why not
function TL.Ready()
  if InCombatLockdown and InCombatLockdown() then return nil, L["Not in combat."] end
  local cfg = config()
  if not cfg or not (C_Traits and C_Traits.PurchaseRank) then return nil, L["The game doesn't let addons put points in here."] end
  if C_ClassTalents.CanEditTalents then
    local ok, can = pcall(C_ClassTalents.CanEditTalents)
    if ok and can == false then return nil, L["You can't change talents right now."] end
  end
  return cfg
end
local function commit(cfg)
  -- (the build you saved in the game's own window follows along, as when you press its button)
  local ok, done = false, false
  if C_ClassTalents.CommitConfig then
    local saved
    pcall(function()
      local s = C_SpecializationInfo.GetSpecialization()
      local id = s and C_SpecializationInfo.GetSpecializationInfo(s)
      saved = id and C_ClassTalents.GetLastSelectedSavedConfigID(id) or nil
      local start = Constants and Constants.TraitConsts and Constants.TraitConsts.STARTER_BUILD_TRAIT_CONFIG_ID
      if saved == cfg or start and saved == start then saved = nil end
    end)
    ok, done = pcall(C_ClassTalents.CommitConfig, saved)
  end
  if not (ok and done == true) and C_Traits.CommitConfig then ok, done = pcall(C_Traits.CommitConfig, cfg) end
  return ok and done == true
end
-- puts these points in, in this order: { key, ... }. Only what was asked for: when the game says no to one, none is learned. Returns how many, or nil, why
function TL.Take(keys)
  local cfg, why = TL.Ready()
  if not cfg then return nil, why end
  local tr = TL.Tree(Q.player.class)
  local free = TL.Free()
  if not tr or #keys < 1 or not free or free < #keys then return nil, L["You have no free point for this."] end
  -- (points somebody put in the game's window and hasn't confirmed: not ours to confirm)
  if C_Traits.ConfigHasStagedChanges then
    local ok, s = pcall(C_Traits.ConfigHasStagedChanges, cfg)
    if ok and s == true then return nil, L["You have points in the game's talent window that aren't confirmed yet. Confirm or undo them first."] end
  end
  for _, k in ipairs(keys) do
    local e = tr.by[k]
    local ok, got = pcall(C_Traits.PurchaseRank, cfg, e and e.id)
    if not e or not ok or got ~= true then pcall(C_Traits.RollbackConfig or function() end, cfg); return nil, L["The game said no to this point."] end
  end
  TL.took = GetTime and GetTime() or 0
  if not commit(cfg) then pcall(C_Traits.RollbackConfig or function() end, cfg); return nil, L["The game said no to this point."] end
  return #keys
end

-- ------------------------------------------------------------------ builds
local function store()
  local db = Q.db
  if type(db.talents) ~= "table" then db.talents = {} end
  return db.talents
end
-- the builds you brought in for a class, for all your characters: { { id, name, nodes = the game's own numbers of the talents in order, given = it had an order
-- of its own, sign = the trees it was made for }, ... }
TL.MOST = 12
function TL.Own(class)
  local t = store()[class]
  if type(t) ~= "table" then t = {}; store()[class] = t end
  for i = #t, 1, -1 do local b = t[i]; if type(b) ~= "table" or type(b.nodes) ~= "string" or type(b.name) ~= "string" or type(b.id) ~= "number" then table.remove(t, i) end end
  return t
end
local function own(class, id) for i, b in ipairs(TL.Own(class)) do if b.id == id then return b, i end end end
-- our builds name a talent by its place in the trees they were made for; the place it has today goes by the game's own number. A patch that moves
-- talents moves nothing in a build. Returns the order, and whether something of it is gone or the trees have changed since
local today = {}
local function moved(class)
  local tr = TL.Tree(class)
  if not tr then return nil end
  if today[class] and today[class].tr == tr then return today[class] end
  local m = { tr = tr, to = {}, back = {} }
  for i, l in ipairs(TD.NODES[class]) do
    local k = 0
    for id in l:gmatch("%d+") do
      k = k + 1
      local was, is = ABC[i] .. PLACE:sub(k, k), tr.node[tonumber(id)]
      if is then m.to[was], m.back[is] = is, was end
    end
  end
  today[class] = m
  return m
end
local function translate(class, text)
  local m = moved(class)
  if not m then return {}, false end
  local o, old = {}, m.tr.sign ~= TD.SIGN[class]
  for _, k in ipairs(TL.Parse(text)) do if m.to[k] then o[#o + 1] = m.to[k] else old = true end end
  return o, old
end
function TL.Specs(class) return Q.GearWeights.SPECS[class] or {} end
-- (two kinds of the same spec for gear share a talent build)
local SAME = { fury2h = "fury", svm = "sv" }
function TL.Spec(key) key = Q.GearWeights.Spec(key); return SAME[key] or key end
function TL.Builds(class) return TD.BUILDS[class] or {} end
-- { order, name, why, given, old = made for other trees } of a spec and a mode: "road", "raid", "pvp" or a number: a build of your own
function TL.Build(class, spec, mode)
  if type(mode) == "number" then
    local b = own(class, mode)
    if not b then return nil end
    local tr, o, old = TL.Tree(class), {}, false
    if tr then
      old = b.sign ~= tr.sign
      for id in b.nodes:gmatch("%d+") do local k = tr.node[tonumber(id)]; if k then o[#o + 1] = k else old = true end end
    end
    return { order = o, name = b.name, own = true, given = b.given, old = old,
      why = b.given and L["Brought in by you, in the order that came with it."] or L["Brought in by you. It came without an order, so Questicus worked one out by the rules of the game."] }
  end
  local b = TL.Builds(class)[spec]
  if not b or type(b[mode]) ~= "string" then return nil end
  local o, old = translate(class, b[mode])
  return { order = o, old = old, why = mode == "road" and L[b.why] or mode == "raid" and L[b.note] or L["Straight from the Wowhead guide."] }
end
-- why this point, on a levelling road
function TL.Why(class, spec, key)
  local m = moved(class)
  key = m and m.back[key]
  if not key then return nil end
  local mine = TD.OWN[class] and TD.OWN[class][spec]
  if mine and mine[key] then return L[mine[key]] end
  local s = TD.TAG[class] or ""
  for i = 1, #s - 2, 3 do if s:sub(i, i + 1) == key then return L[TD.WHY[s:sub(i + 2, i + 2)]] end end
end
-- which of your class's builds fits what you are: your spec, unless most of your points lie in a tree that isn't its own
local function main(r) local s = TL.Sums(r); local b = 1; for i = 2, 3 do if s[i] > s[b] then b = i end end return b end
function TL.Mine()
  local class = Q.player.class
  local builds = TL.Builds(class)
  local spec = TL.Spec(Q.Gear:Role())
  if not builds[spec] then spec = nil end
  local r = TL.Now()
  local n = r and TL.Total(r) or 0
  if spec and (n < 5 or main(TL.Count(translate(class, builds[spec].road))) == main(r)) then return spec end
  local best, most = nil, -1
  for _, s in ipairs(TL.Specs(class)) do
    local k = TL.Spec(s[1])
    local b = builds[k] and (translate(class, builds[k].road))
    if b and (n == 0 or main(TL.Count(b)) == main(r)) then
      local fit = n - TL.Stray(b, r or {})
      if fit > most then best, most = k, fit end
    end
  end
  return best or spec
end
-- (with two sets of talents in the game, each follows a build of its own)
local function set() local ok, g = pcall(C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup or function() end); return ok and num(g) or 1 end
local function follows() local c = Q.char; if type(c.talent) ~= "table" then c.talent = {} end return c.talent end
-- the build you follow: spec, mode. Yours when you picked one, else the levelling build of what you are; at 60 the one for raids, unless your points are the levelling ones
function TL.Followed()
  local f = Q.char and follows()[set()]
  if type(f) == "table" and TL.Build(Q.player.class, f[1], f[2]) then return f[1], f[2], true end
  local spec = TL.Mine()
  -- (level 60: whichever of the two your points look like; none spent: the one for raids)
  if spec and (Q.player.level or 1) >= 60 then
    local raid, road, r = TL.Build(Q.player.class, spec, "raid"), TL.Build(Q.player.class, spec, "road"), TL.Now() or {}
    if raid and TL.Stray(raid.order, r) <= TL.Stray(road.order, r) then return spec, "raid", false end
  end
  return spec, "road", false
end
function TL.Follow(spec, mode) follows()[set()] = spec and { spec, mode } or nil; Q:Send("QC_TALENTS") end
-- (whoever else followed it goes back to the build of their spec: its number is never given again)
function TL.Drop(class, id)
  local _, i = own(class, id)
  if i then table.remove(TL.Own(class), i); Q:Send("QC_TALENTS") end
end
-- the next points of the build you follow: { key, ... } (as many as you have free), the whole road, what no longer fits, the build
function TL.Next()
  local tr, r, free = TL.Tree(Q.player.class), TL.Now(), TL.Free()
  if not tr or not r or not free then return {}, {}, {}, nil end
  local spec, mode = TL.Followed()
  local b = spec and TL.Build(Q.player.class, spec, mode)
  if not b then return {}, {}, {}, nil end
  local road, lost = TL.Road(tr, b.order, r)
  local l = {}
  for i = 1, min(free, #road) do l[i] = road[i].key end
  return l, road, lost, b, spec, mode
end

-- ------------------------------------------------------------------ bring in and share
-- Wowhead's letters for the order (it leaves out those that look alike)
local LETTERS = "abcdefghjkmnpqrstvwz"
local CLASS = {}
for _, c in ipairs(TL.CLASSES) do CLASS[c:lower()] = c end
-- a pasted text: { class, order, given }, or nil, what is wrong
function TL.Read(text)
  text = tostring(text or ""):gsub("%s+", "")
  if text == "" then return nil, L["Nothing pasted yet."] end
  local no = L["This build doesn't fit the talents of today."]
  local c, code, sign = text:match("^QT1:(%l+):(%w+):?(%d*)$")
  if c and CLASS[c] then
    local tr = TL.Tree(CLASS[c])
    if not tr then return nil, L["ForeverDB is too old for the talents of Forever: update it."] end
    local order, r = TL.Parse(code), {}
    if sign ~= "" and tonumber(sign) ~= tr.sign or #code % 2 == 1 or #order > TL.POINTS then return nil, no end
    for _, k in ipairs(order) do if not TL.Fits(tr, r, k) then return nil, no end r[k] = (r[k] or 0) + 1 end
    return { class = CLASS[c], order = order, given = true }
  end
  local c2, rest = text:match("talent%-calc/(%l+)/([^?#]+)")
  if not c2 or not CLASS[c2] then return nil, L["That is not a Wowhead talent link or a Questicus code."] end
  local class = CLASS[c2]
  local tr = TL.Tree(class)
  if not tr then return nil, L["ForeverDB is too old for the talents of Forever: update it."] end
  local dig, seq = rest:match("^([^/]+)/?(%w*)")
  dig = dig:gsub("_.*$", ""):gsub("^v%l+", ""):gsub("^v2", "")
  if dig:find("[^%d%-]") or not dig:find("[1-9]") then return nil, L["No talents found in that link."] end
  local pts, i = {}, 0
  for part in (dig .. "-"):gmatch("(%d*)%-") do
    i = i + 1
    for p = 1, #part do
      local n = tonumber(part:sub(p, p))
      if n > 0 then
        local e = tr[i] and tr[i].list[p]
        if not e or n > e.max then return nil, no end
        pts[e.key] = n
      end
    end
  end
  if TL.Total(pts) > TL.POINTS then return nil, no end
  if seq ~= "" then
    local order, r, tree, fine = {}, {}, 1, true
    for ch in seq:gmatch(".") do
      if ch:find("[012]") then tree = tonumber(ch) + 1
      else
        local at = LETTERS:find(ch:lower(), 1, true)
        local e = at and tr[tree].list[at]
        if not e then fine = false; break end
        for _ = 1, ch:find("%l") and 1 or e.max - (r[e.key] or 0) do
          if not TL.Fits(tr, r, e.key) then fine = false; break end
          r[e.key] = (r[e.key] or 0) + 1
          order[#order + 1] = e.key
        end
        if not fine then break end
      end
    end
    for k, n in pairs(pts) do if r[k] ~= n then fine = false end end
    for k in pairs(r) do if not pts[k] then fine = false end end
    if fine then return { class = class, order = order, given = true } end
  end
  local order = TL.Order(tr, pts)
  if not order then return nil, no end
  return { class = class, order = order, given = false }
end
-- keeps it; returns its number
function TL.Keep(b, name)
  local l, tr = TL.Own(b.class), TL.Tree(b.class)
  if not tr then return nil, L["ForeverDB is too old for the talents of Forever: update it."] end
  if #l >= TL.MOST then return nil, L("You have %d builds of your own already: take one out first.", TL.MOST) end
  name = tostring(name or ""):gsub("[|%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  local db = store()
  local id = max(tonumber(db.last) or 0, 0) + 1
  for _, c in ipairs(TL.CLASSES) do for _, o in ipairs(TL.Own(c)) do id = max(id, o.id + 1) end end
  db.last = id
  local n = {}
  for i, k in ipairs(b.order) do n[i] = tr.by[k].id end
  l[#l + 1] = { id = id, name = name ~= "" and name or L("My build %d", #l + 1), nodes = table.concat(n, ","), given = b.given or nil, sign = tr.sign }
  Q:Send("QC_TALENTS")
  return id
end
function TL.Code(class, order) local tr = TL.Tree(class); return "QT1:" .. class:lower() .. ":" .. table.concat(order) .. (tr and ":" .. tr.sign or "") end
function TL.Link(class, order)
  local tr = TL.Tree(class)
  if not tr then return "" end
  local r, dig, seq, tree = TL.Count(order), {}, {}, nil
  for i, t in ipairs(tr) do
    local s = {}
    for k, e in ipairs(t.list) do s[k] = r[e.key] or 0 end
    dig[i] = table.concat(s):gsub("0+$", "")
  end
  for _, k in ipairs(order) do
    local e = tr.by[k]
    if e.tree ~= tree then tree = e.tree; seq[#seq + 1] = tostring(tree - 1) end
    local at = PLACE:find(k:sub(2), 1, true)
    -- (a tree with more talents than Wowhead has letters: without the order, it works one out itself)
    if at > #LETTERS then seq = nil; break end
    seq[#seq + 1] = LETTERS:sub(at, at)
  end
  return "https://www.wowhead.com/forever/talent-calc/" .. class:lower() .. "/v2" .. table.concat(dig, "-"):gsub("%-+$", "") .. "_t0" .. (seq and "/" .. table.concat(seq) or "")
end

for _, ev in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED", "ACTIVE_COMBAT_CONFIG_CHANGED", "TRAIT_CONFIG_LIST_UPDATED", "PLAYER_LEVEL_UP" }) do
  Q:On(ev, function() Q.Throttle("talents", 0.3, function() Q:Send("QC_TALENTS") end) end)
end
-- (it said yes and then no)
Q:On("CONFIG_COMMIT_FAILED", function()
  if TL.took and (GetTime and GetTime() or 0) - TL.took < 10 then TL.took = nil; Q:Print(L["The game said no to this point."]) end
  Q:Send("QC_TALENTS")
end)
