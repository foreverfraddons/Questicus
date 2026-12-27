-- Questicus' bosses: which ones a dungeon has, their pictures, how the fight works, what they drop (with drop chances)
-- and which are dead in this run. Shown by the boss window (RunWindow.lua: the guide's window inside a dungeon) and the
-- big window's Dungeons page.
-- Sources: the game's Adventure Guide (bosses, portraits, abilities, loot), ForeverDB (levels, drop
-- chances, named elites) and bosses this account has fought (recorded, for WoW Forever's new
-- dungeons until the data has them). The author can add fight notes ("boss:<name>").
local Q = Questicus
local L = Q.L
local T, D, QS = Q.T, Q.Data, Q.Quests
local BT = {}
Q.Bosses = BT

local DIM = T.HEX.dim
local function c(hex, s) return Q.Color(hex, s) end

-- ------------------------------------------------------------------ Adventure Guide
local ej = {}
local function ejName(s) return (s or ""):lower():gsub("^the ", ""):gsub("[^%w]", "") end
local function ejInstance(dname)
  if not EJ_GetNumTiers then      -- the Adventure Guide loads on demand
    local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
    if load then pcall(load, "Blizzard_EncounterJournal") end
  end
  if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex) then return end
  local want = ejName(dname)
  local okT, nt = pcall(EJ_GetNumTiers)
  for tier = 1, (okT and nt or 0) do
    pcall(EJ_SelectTier, tier)
    for i = 1, 200 do
      local ok, id, name = pcall(EJ_GetInstanceByIndex, i, false)
      if not (ok and id) then break end
      local n = ejName(name)
      if n == want or n:find(want, 1, true) or want:find(n, 1, true) then return id end
    end
  end
end
local function strip(s)
  return (s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("%$%b{}", ""):gsub("%$%w+", "")
end
-- bosses of a dungeon from the Adventure Guide: { name, encounter, icon, display, abilities = {...}, loot = {...} }
local function ejBosses(dname)
  if ej[dname] ~= nil then return ej[dname] or nil end
  ej[dname] = false
  local inst = ejInstance(dname)
  if not (inst and EJ_GetEncounterInfoByIndex) then return end
  pcall(EJ_SelectInstance, inst)
  local out = {}
  for j = 1, 30 do
    local ok, name, desc, enc, root = pcall(EJ_GetEncounterInfoByIndex, j, inst)
    if not (ok and name and enc) then break end
    local b = { name = name, desc = strip(desc), encounter = enc, abilities = {}, loot = {} }
    if EJ_GetCreatureInfo then
      local ok2, _, _, _, display, icon = pcall(EJ_GetCreatureInfo, 1, enc)
      if ok2 then b.display, b.icon = display, icon end
    end
    -- abilities: the section tree, first two levels
    local GS = C_EncounterJournal and C_EncounterJournal.GetSectionInfo
    if GS and root then
      local function walk(id, depth)
        local n = 0
        while id and n < 20 and #b.abilities < 14 do
          n = n + 1
          local ok3, sec = pcall(GS, id)
          if not (ok3 and sec) then break end
          if sec.title and not sec.filteredByDifficulty then
            b.abilities[#b.abilities + 1] = { title = strip(sec.title), text = strip(sec.description), depth = depth }
          end
          if depth < 2 and sec.firstChildSectionID then walk(sec.firstChildSectionID, depth + 1) end
          id = sec.siblingSectionID
        end
      end
      walk(root, 1)
    end
    -- loot
    if EJ_SelectEncounter and EJ_GetNumLoot and C_EncounterJournal and C_EncounterJournal.GetLootInfoByIndex then
      pcall(EJ_SelectEncounter, enc)
      local okN, nl = pcall(EJ_GetNumLoot)
      for k = 1, math.min(okN and nl or 0, 30) do
        local ok4, li = pcall(C_EncounterJournal.GetLootInfoByIndex, k)
        if ok4 and li and li.itemID then b.loot[#b.loot + 1] = li.itemID end
      end
    end
    out[#out + 1] = b
  end
  if #out > 0 then ej[dname] = out; return out end
end

-- ------------------------------------------------------------------ drops (ForeverDB)
local dropsOf
local function npcDrops(nid)
  if not dropsOf then
    dropsOf = {}
    for item, t in pairs(D.db.drop or {}) do
      for i = 1, D:CraftedOnly(item) and 0 or #t - 1, 2 do
        local n = t[i]
        local l = dropsOf[n]
        if not l then l = {}; dropsOf[n] = l end
        l[#l + 1] = { item, (t[i + 1] or 0) / 10000 }
      end
    end
  end
  return dropsOf[nid] or {}
end
BT.NpcDrops = npcDrops

-- quests that need an item: as an objective (qx 10), or as a part you put together (qx 21)
local questItems
local function questsFor(item)
  if not questItems then
    questItems = {}
    for qid, x in pairs(D.db.qx or {}) do
      for _, it in ipairs(x[10] or {}) do questItems[it] = questItems[it] or {}; table.insert(questItems[it], { qid, "obj" }) end
      for _, it in ipairs(x[21] or {}) do questItems[it] = questItems[it] or {}; table.insert(questItems[it], { qid, "part" }) end
    end
  end
  return questItems[item]
end
local function iname(id) return Q.GetItemInfo(id) or D:Name("i" .. id) end
-- "[A] + [B] -> [C]" for a quest whose objective item is made from parts (qx 21), or nil
function BT.CombineText(qid)
  local x = D:QuestExtra(qid)
  if not (x and x[21] and #x[21] > 0 and x[10] and #x[10] > 0) then return end
  local parts = {}
  for _, it in ipairs(x[21]) do parts[#parts + 1] = c(T.HEX.white, "[" .. iname(it) .. "]") end
  local made = {}
  for _, it in ipairs(x[10]) do made[#made + 1] = c(T.HEX.gold, "[" .. iname(it) .. "]") end
  return table.concat(parts, " + ") .. "  ->  " .. table.concat(made, ", ")
end
local function dropSources(item)
  local t = D.db.drop and D.db.drop[item]
  return t and math.floor(#t / 2) or 0
end

-- ------------------------------------------------------------------ the boss list
local function recorded(dname)
  local r = QuesticusCollect and QuesticusCollect.dboss and QuesticusCollect.dboss[dname]
  return r or {}
end
-- Which creature a boss of the list is. Two creatures can have one name, and a boss you fought may be written down by his name alone (then
-- his loot stood under "Other mobs in there": a player's picture of City of Dalaran, 2026-12-26). ForeverDB's list of the dungeon itself knows best.
-- (the game's list calls these otherwise than they are called in there: the only ones left over on both sides, the same encounter)
local CALLED = {
  [2959] = { ["mana elemental"] = 246016 },
  [2999] = { ["the butcher"] = 250660 },
  [3039] = { ["handler ashka"] = 259281, ["overseer mugg"] = 258968 },
  [3065] = { ["infurnus"] = 261316 },
}
local inThere = {}                    -- [instance] = { [name] = creature }
-- (by the dungeon's instance number; nil: its list doesn't know that name)
function BT.CreatureIn(inst, name)
  local db = inst and D.db and D.db.inst and D.db.inst[inst]
  local k = name:lower()
  if db then
    local by = inThere[inst]
    if not by then
      by = {}
      for _, b in ipairs(db.b or {}) do
        for _, id in ipairs(b.n or {}) do
          local n = D.db.npc[id]
          n = n and n[1] and n[1]:lower()
          if n and not by[n] then by[n] = id end
        end
      end
      inThere[inst] = by
    end
    local also = CALLED[inst] and CALLED[inst][k]
    return by[k] or also and D.db.npc[also] and also or nil
  end
end
local function creature(e, name, nid)
  local p = Q.Dungeons and Q.Dungeons.PlaceOf and Q.Dungeons.PlaceOf(e.area, e.name)
  local id = BT.CreatureIn(p and p.id, name) or nid
  if id then return id end
  local ids = D:NPCByName(name)
  return ids and ids[1]
end
local list
-- the bosses of a dungeon: those the run guide knows, in walking order, then the others the game or the database has
function BT:List(e)
  local l = list(e)
  local plan, last = nil, nil
  if Q.RunGuide and Q.RunGuide.Bosses then plan, last = Q.RunGuide.Bosses(e.area, e.wing) end
  if not plan then return l end
  local by, used, out = {}, {}, { last = last }
  for _, b in ipairs(l) do by[b.name:lower()] = b; if b.nid then by[b.nid] = by[b.nid] or b end end
  for i, p in ipairs(plan) do
    -- (two in one fight: the game has it under both their names)
    p.enc = p.spec.enc
    if p.enc and by[p.enc:lower()] then used[by[p.enc:lower()]] = true end
    local b = by[p.name:lower()] or p.nid and by[p.nid]
    if b then used[b] = true; for k, v in pairs(b) do if p[k] == nil then p[k] = v end end end
    out[i] = p
  end
  for _, b in ipairs(l) do if not used[b] then b.extra = true; out[#out + 1] = b end end
  return out
end
function list(e)
  local out, byName = {}, {}
  local names = Q.Dungeons and Q.Dungeons.BossNames and Q.Dungeons.BossNames(e)
  local function add(b)
    local k = b.name:lower()
    local had = byName[k]
    if had then
      for key, v in pairs(b) do if had[key] == nil then had[key] = v end end
      return
    end
    byName[k] = b
    out[#out + 1] = b
  end
  -- the Adventure Guide can hold a dungeon's modern version (other bosses): use it only when its
  -- bosses are the ones ForeverDB knows in there, else just borrow its details for matching names
  local guide = ejBosses(e.name) or {}
  local dbList = e.mobs and e.mobs.bossList or {}
  local known = {}
  for _, b in ipairs(dbList) do known[b.name:lower()] = b end
  local overlap = 0
  for _, b in ipairs(guide) do if known[b.name:lower()] then overlap = overlap + 1 end end
  if #guide > 0 and (#dbList == 0 or overlap > 0) then
    for _, b in ipairs(guide) do
      local k = known[b.name:lower()]
      local ids = D:NPCByName(b.name)
      b.nid = (k and k.nid) or (ids and ids[1])
      b.lvl = k and k.lvl
      add(b)
    end
  end
  -- ForeverDB: boss-rank and named elites
  if #out == 0 or overlap > 0 then
    for _, b in ipairs(dbList) do
      if #out == 0 or not byName[b.name:lower()] then
        if overlap == 0 then add({ name = b.name, nid = b.nid, lvl = b.lvl }) end
      end
    end
  end
  -- bosses fought here before (recorded): WoW Forever's own dungeons
  local rec = recorded(e.name)
  local extra = {}
  for nid, r in pairs(rec) do extra[#extra + 1] = { name = r.name, nid = tonumber(nid), order = r.order or 99, hp = r.hp } end
  table.sort(extra, function(a, b) return a.order < b.order end)
  for _, b in ipairs(extra) do add(b) end
  -- the game's own boss list for this dungeon (Questicus Maps' data): only those, in its order - quest
  -- NPCs and named elites that aren't bosses stay out
  if names then
    local real = {}
    for _, n in ipairs(names) do
      local b = byName[n:lower()]
      local had = b ~= nil
      b = b or { name = n }
      b.nid = creature(e, n, b.nid)
      local np = b.nid and not had and D:NPC(b.nid)
      b.lvl = b.lvl or np and (np[4] or np[3]) or nil
      real[#real + 1] = b
    end
    return real
  end
  -- no list: leave out friendly NPCs (quest givers, prisoners)
  for _, b in ipairs(out) do b.nid = creature(e, b.name, b.nid) end
  local kept = {}
  for _, b in ipairs(out) do if not (b.nid and D:Faction(b.nid)) then kept[#kept + 1] = b end end
  return kept
end

-- ------------------------------------------------------------------ kills this run
local function run(area)
  local r = Q.char.bossRun
  local now = time and time() or 0
  if not r or r.area ~= area or (now - (r.t or 0)) > 3 * 3600 then
    r = { area = area, killed = {}, t = now }
    Q.char.bossRun = r
  end
  return r
end
-- kills live in the current run (Runs.lua); a run is started for the dungeon when needed
local function runFor(area)
  local R = Q.Runs
  local cur = R and R:Current()
  if cur and cur.area == area and not cur.ended then return cur end
end
function BT:Killed(area, name)
  if Q.Runs then return runFor(area) ~= nil and Q.Runs:Killed(name) end
  return run(area).killed[name:lower()] == true
end
function BT:KillTime(area, name)
  local cur = runFor(area)
  local k = cur and cur.kills[name:lower()]
  return k and k.t
end
-- is there a run of it to tick him off in?
function BT:CanTick(area)
  if not Q.Runs then return true end
  local here = BT:Current()
  return (runFor(area) or here and here.area == area) and true or false
end
function BT:SetKilled(area, name, v)
  if Q.Runs then
    local here = BT:Current()
    if not runFor(area) and here and here.area == area then Q.Runs:Begin(here) end
    -- (another dungeon's, in the big window: there is no run of it to tick him off in)
    if not runFor(area) then return end
    if v then Q.Runs:Kill(name, "hand") else Q.Runs:Unkill(name) end
  else
    local r = run(area)
    r.killed[name:lower()] = v or nil
    r.t = time and time() or 0
  end
  if not v and Q.RunGuide then Q.RunGuide.Untick(name) end
  BT:Refresh()
end

-- ------------------------------------------------------------------ pictures, loot, the fight (drawn by RunWindow.lua and the big window's Dungeons page)
-- a creature's face as a still picture: its model, once loaded zoomed on the face, frozen on the first frame of
-- standing (not moving about)
function BT.Still(m, nid)
  if not (m and nid and m.SetCreature) then return end
  -- (NOTHING else until the game says the model is there: ClearModel and then SetPortraitZoom on the still empty one took the whole game
  -- down, crash reports 2026-12-23. A pcall doesn't help against that)
  m.there = false
  pcall(m.SetCreature, m, nid)
end
-- the model is loaded (its OnModelLoaded): zoomed on the face and frozen
function BT.Loaded(m, nid)
  if not nid then return end
  local ok, file = pcall(m.GetModelFileID or function() return 1 end, m)
  if ok and not Q.Secret(file) and (file == nil or file == 0) then return end        -- (empty after all)
  m.there = nid
  if m.SetPortraitZoom then pcall(m.SetPortraitZoom, m, 1) end
  if m.SetAnimation then pcall(m.SetAnimation, m, 0) end
  if m.FreezeAnimation then pcall(m.FreezeAnimation, m, 0, 0, 0) end
  if m.SetPaused then pcall(m.SetPaused, m, true) end
end
-- The picture: the creature's own portrait (its model, like the target frame's), else the Adventure Guide's picture, else a skull.
-- f = { model, icon, nid }; the same creature isn't loaded again
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
-- The creature's round portrait, as the target frame draws it, instead of its model: a model can't be cut round (user 2026-12-23: "circles
-- around the bosses need cleaned up they are not solid and nice looking"). The model tells which look it has; true = the portrait is up
local looks = {}
-- which part of its picture a face shows, left to right: its mask comes off for that (under a mask the client keeps the old part)
local function part(f, l, r)
  if f.partL == l and f.partR == r then return end
  f.partL, f.partR = l, r
  local off = f.mask and pcall(f.icon.RemoveMaskTexture, f.icon, f.mask)
  f.icon:SetTexCoord(l, r, 0, 1)
  if off then pcall(f.icon.AddMaskTexture, f.icon, f.mask) end
end
local function portrait(f, nid)
  if not SetPortraitTextureFromCreatureDisplayID then return false end
  local id = looks[nid]
  -- (a model from the pool still tells the last creature's look until its own is there)
  if not id and f.model.there == nid and f.model.GetDisplayInfo then
    local ok, d = pcall(f.model.GetDisplayInfo, f.model)
    if ok and not Q.Secret(d) and type(d) == "number" and d > 0 then id = d; looks[nid] = d end
  end
  if not id or not pcall(SetPortraitTextureFromCreatureDisplayID, f.icon, id) then return false end
  local ok, tex = pcall(f.icon.GetTexture, f.icon)
  if not ok or tex == nil then return false end
  part(f, 0, 1)
  f.icon:Show(); f.model:Hide()
  f.round = true
  if f.hole then f.hole:Hide() end
  return true
end
BT.Portrait = portrait
function BT.Face(f, b)
  local nid = b and b.nid
  if not nid and b and b.name then local ids = D:NPCByName(b.name); nid = ids and ids[1] end
  local key = nid or b and (b.icon or b.display) or false
  if f.face == key and f.shown then return end
  f.face, f.nid, f.shown, f.round = key, nid, true, false
  if f.hole then f.hole:Show() end
  local function flat()
    -- (a picture is cut round by its mask)
    f.round = f.mask ~= nil and f.mask ~= false
    if f.hole then f.hole:SetShown(not f.round) end
    f.model:Hide(); f.icon:Show()
    part(f, b and b.icon and 0.2 or 0, b and b.icon and 0.8 or 1)
    if b and b.icon then f.icon:SetTexture(b.icon)
    elseif b and b.display and b.display ~= 0 and SetPortraitTextureFromCreatureDisplayID then pcall(SetPortraitTextureFromCreatureDisplayID, f.icon, b.display)
    else f.icon:SetTexture(SKULL) end
  end
  if not (nid and f.model.SetCreature) then flat(); return end
  if looks[nid] and portrait(f, nid) then return end
  f.icon:Hide(); f.model:Show()
  -- (its portrait comes when the model is there: Kit.lua's OnModelLoaded)
  BT.Still(f.model, nid)
  -- no model came (the game doesn't have that creature to hand): a flat picture instead
  Q.After(0.8, function()
    if f.face ~= key or f.round or not f.model:IsVisible() then return end
    if portrait(f, nid) or not f.model.GetModelFileID then return end
    local ok, fid = pcall(f.model.GetModelFileID, f.model)
    if ok and (Q.Secret(fid) or fid and fid ~= 0) then return end
    flat()
  end)
end

-- a window always comes up on top of everything else (other addons' windows included)
function BT.Front(f)
  if not f then return end
  f:SetFrameStrata("DIALOG")
  if f.SetToplevel then f:SetToplevel(true) end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:Show()
  if f.Raise then f:Raise() end
end

-- the kind of an item: "Head, Plate"
function BT.ItemSub(id)
  if not (C_Item and C_Item.GetItemInfoInstant) then return "" end
  local ok, _, itype, sub, loc = pcall(C_Item.GetItemInfoInstant, id)
  if not ok then return "" end
  local slot = loc and loc ~= "" and _G[loc] or nil
  if slot and sub and sub ~= "" and itype ~= sub and not (sub == "Miscellaneous" or sub == "Junk") then
    if slot == sub then return slot end
    return slot .. ", " .. sub
  end
  return slot or sub or itype or ""
end
-- what a boss drops, sorted into: "boss" (his own, blue or better), "quest", "recipe", "world" (blue or better, drops anywhere)
-- -> { { id, chance, q, cat, quest = id, part = put together with others for it }, ... }, best quality first
function BT:Loot(b)
  local items, seen = {}, {}
  local function sort(id, chance)
    if seen[id] then return end
    local rec = D:Item(id)
    local q, class = rec and rec[2], rec and rec[5]
    if not q and C_Item and C_Item.GetItemQualityByID then q = C_Item.GetItemQualityByID(id) end
    local qs = questsFor(id)
    local cat
    local mine = false
    for _, x in ipairs(qs or {}) do if QS.log[x[1]] then mine = true end end
    -- (cloth, potions and gear that some quest somewhere wants: only a quest item while you're on that quest)
    if class == 9 then cat = "recipe"
    elseif class == 12 or mine or qs and class ~= 2 and class ~= 4 and dropSources(id) <= 10 then cat = "quest"
    elseif q and q >= 3 then cat = (chance == nil or dropSources(id) <= 4 or chance >= 0.03) and "boss" or "world" end
    if not cat then return end
    seen[id] = true
    -- (of several quests: the one you're on)
    local quest = qs and qs[1]
    for _, x in ipairs(qs or {}) do if QS.log[x[1]] then quest = x; break end end
    items[#items + 1] = { id = id, chance = chance, q = q or (cat == "boss" and 3 or 1), cat = cat, quest = cat == "quest" and quest and quest[1] or nil,
      part = quest and quest[2] == "part" or nil }
  end
  for _, d in ipairs(b.nid and npcDrops(b.nid) or {}) do sort(d[1], d[2]) end
  for _, id in ipairs(b.loot or {}) do if not D:CraftedOnly(id) then sort(id, nil) end end
  table.sort(items, function(x, y)
    if (x.q or 0) ~= (y.q or 0) then return (x.q or 0) > (y.q or 0) end
    if (x.chance or -1) ~= (y.chance or -1) then return (x.chance or -1) > (y.chance or -1) end
    return x.id < y.id
  end)
  return items
end
function BT.Percent(chance)
  if not chance or chance <= 0 then return "?" end
  return chance >= 0.1 and ("%d%%"):format(math.floor(chance * 100 + 0.5)) or ("%.1f%%"):format(chance * 100)
end
-- his name in your language; a row of fights by the name of the event, not of one of them
function BT:Name(b)
  if b.spec and b.spec.fights then return L[b.name] end
  return b.nid and D.db.npc and D.db.npc[b.nid] and D:Name("c" .. b.nid) or b.name
end
-- level, health, what the guide says, the abilities and the author's notes of a boss, as lines
function BT:Fight(b)
  local out = {}
  local function add(s) out[#out + 1] = s end
  local hp = b.hp or (QuesticusCollect and QuesticusCollect.bhp and b.nid and QuesticusCollect.bhp[b.nid])
  if hp then add(c(DIM, L["Health: "]) .. hp) end
  if b.desc and b.desc ~= "" then add(c(DIM, b.desc:sub(1, 240))) end
  local note = Q.Author and Q.Author.BossNote and Q.Author:BossNote(b.name)
  if note then add(c(T.HEX.white, note)) end
  for i, a in ipairs(b.abilities or {}) do
    if i > 10 then break end
    local pad = a.depth and a.depth > 1 and "    - " or "- "
    add(pad .. c(T.HEX.white, a.title) .. ((a.text and a.text ~= "") and c(DIM, ": " .. a.text:sub(1, 160)) or ""))
  end
  return out, note ~= nil or #(b.abilities or {}) > 0
end
local RANKS = { [1] = "Elite", [2] = "Rare elite", [3] = "Boss", [4] = "Rare" }
function BT:Rank(b)
  local n = b.nid and D:NPC(b.nid)
  local lo, hi, rank = n and n[3], n and n[4], n and n[5]
  local lv = lo and hi and lo ~= hi and lo .. "-" .. hi or hi or lo or b.lvl
  local t = {}
  if lv then t[1] = L("Level %s", lv) end
  if rank and RANKS[rank] then t[#t + 1] = L[RANKS[rank]] end
  return table.concat(t, ", ") .. (n and n[2] and "  <" .. n[2] .. ">" or "")
end

-- a dungeon's bosses, one boss: in the big window's Dungeons page (they were windows of their own; user 2026-12-23)
function BT:Show(e)
  if e and Q.Hub then Q.Hub.Show("dungeons", { area = e.area, wing = e.wing }) end
end
function BT:ShowBoss(e, b)
  if e and b and Q.Hub then Q.Hub.Show("dungeons", { area = e.area, wing = e.wing, boss = b.name }) end
end
function BT:Refresh()
  if Q.RunWindow then Q.RunWindow.Soon(0.05) end
  if Q.Hub then Q.Hub.Soon(0.1) end
end

-- ------------------------------------------------------------------ where am I
local function dungeonByName(name)
  if not (name and Q.Dungeons) then return end
  local want = ejName(name)
  for _, e in ipairs(Q.Dungeons:List()) do
    local n = ejName(e.name)
    if n == want or n:find(want, 1, true) or want:find(n, 1, true) then return e end
  end
end
BT.DungeonByName = dungeonByName
function BT:Current()
  if not GetInstanceInfo then return end
  local name, itype, _, _, _, _, _, mapID = GetInstanceInfo()
  if itype ~= "party" then return end
  local area = mapID and D.INSTANCE_AREA[mapID]
  if area and Q.Dungeons then
    -- a dungeon with wings (Scarlet Monastery, Dire Maul): the wing you're in
    local wg = Q.Dungeons.WingHere and Q.Dungeons.WingHere(mapID)
    if wg then
      local e = Q.Dungeons.EntryOf(area, wg.short)
      if e then return e end
    end
    for _, e in ipairs(Q.Dungeons:List()) do if e.area == area or e.name == (D:Dungeon(area) or {})[1] then return e end end
  end
  return dungeonByName(name)
end
-- the key of an entry (a wing is a dungeon of its own)
-- a boss or mob seen inside: it tells which wing you're in (where the map and your position can't)
local function sawWing(unit)
  if not (GetInstanceInfo and Q.Dungeons and Q.Dungeons.SawNPC) then return end
  local _, itype, _, _, _, _, _, mapID = GetInstanceInfo()
  if itype ~= "party" or not Q.Dungeons.Wings(mapID) then return end
  local kind, id = Q.ParseGUID(Q.UnitGUID(unit))
  if (kind == "Creature" or kind == "Vehicle") and id and Q.Dungeons.SawNPC(mapID, id) then
    Q.After(0.2, function()
      BT:Refresh()
      if Q.Runs and Q.Runs.Refresh then Q.Runs.Refresh() end      -- (the run is that wing's too)
    end)
  end
end
BT.SawWing = sawWing
Q:On("PLAYER_TARGET_CHANGED", function() sawWing("target") end)

-- record bosses you fight (new dungeons) and tick them off
local function record(e, nid, name)
  if not (e and name) or Q.db.collect == false or not QuesticusCollect then return end
  QuesticusCollect.dboss = QuesticusCollect.dboss or {}
  local t = QuesticusCollect.dboss[e.name] or {}
  QuesticusCollect.dboss[e.name] = t
  local key = tostring(nid or name)
  if not t[key] then
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    t[key] = { name = name, order = n + 1 }
  end
end
local function npcOf(guid)
  local kind, id = Q.ParseGUID(guid)
  if kind == "Creature" or kind == "Vehicle" then return id end
end
local function bossUnits()
  for i = 1, 5 do if UnitExists and UnitExists("boss" .. i) then sawWing("boss" .. i) end end
  local e = BT:Current()
  if not e then return end
  for i = 1, 5 do
    local u = "boss" .. i
    if UnitExists and UnitExists(u) then
      local guid, name = Q.UnitGUID(u), Q.UnitName(u)
      if name then
        record(e, npcOf(guid), name)
        local okh, hp = pcall(UnitHealthMax, u)
        local secret = issecretvalue and okh and issecretvalue(hp)
        if okh and not secret and type(hp) == "number" and hp > 0 and QuesticusCollect then
          local nid = npcOf(guid)
          if nid then QuesticusCollect.bhp = QuesticusCollect.bhp or {}; QuesticusCollect.bhp[nid] = hp end
        end
      end
    end
  end
  BT:Refresh()
end
Q:On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", bossUnits)
Q:On("ENCOUNTER_START", function(_, name)
  local e = BT:Current()
  if e and type(name) == "string" and not Q.Secret(name) then record(e, nil, name) end
  bossUnits()
end)
-- boss kills (boss events, deaths, corpses) are recorded by the run log (Runs.lua)
-- (no combat log: WoW Forever forbids addons from registering COMBAT_LOG_EVENT_UNFILTERED)

Q:Command("bosses", "the bosses of the dungeon you're in (or the route's dungeon)", function()
  -- (inside: the guide window is the boss window)
  if Q.RunWindow and Q.RunWindow.Bring() then return end
  local e = BT:Current()
  if not e and Q.char.dmode and Q.Dungeons then
    for _, x in ipairs(Q.Dungeons:List()) do
      if x.area == Q.char.dmode and (not x.wing or not Q.char.dwing or x.wing == Q.char.dwing) then e = e or x end
    end
  end
  if e then BT:Show(e) else Q:Print(L["not in a dungeon - open one from the dungeons panel"]) end
end)
