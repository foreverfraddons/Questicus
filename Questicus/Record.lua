-- Questicus recorder, part 2: everything else the game shows while you play that ForeverDB (and so
-- Questicus' routes) can use. Saved in QuesticusCollect (account-wide) next to Collect.lua's tables,
-- sent with your recordings (the sync), merged by forever-db's tools/build.py.
--   gold    [npc]  = { n = corpses looted, c = copper total, lo, hi }      money per kill
--   skinl   [npc]  = { n = skinned, i = { [item] = count } }              skinning loot (not kill loot)
--   fishl   [uiMap]= { n = catches, i = { [item] = count } }               fishing loot per zone
--   gathl   ["o:id"] = { n, i }                                            herb / ore / chest loot (when Command Center isn't recording loot)
--   taxi    [npc]  = { t, at = node name, nodes = { [name] = { cost, x, y } } }   flight masters, their routes and prices
--   trn     [npc]  = { t, s = { [name] = { cost, level, skill, skillRank, sub } } } what trainers teach
--   qinfo   [quest]= { o = objectives text, xp, m = money, grp, minlv, item = started by item }  quest details
--   qoff    [npc]  = { [quest] = lowest level it was offered at }          quests an NPC really offers
--   qmiss   [quest]= { [npc] = level }                                     quests the database says the NPC gives, but it didn't
--   qrep    [quest]= { [faction] = gain }                                  reputation for handing a quest in
--   area    [uiMap]= { [subzone] = { x, y, ... } }                         subzone names over the map
--   enc     [encounterID] = { name, instance, map }                        dungeon / raid encounters
--   rare    [npc]  = { { t, map, x, y }, ... }                             rares seen and when (respawn timers)
--   oskill  [object]= { profession, level }                                skill an herb / vein / chest needs
--   itemx   [item] = { name, quality, ilvl, reqLevel, class, subclass, equipLoc, sell, stack }  items ForeverDB doesn't have
--   ctype   [npc]  = { creature type, family }
--   qtext   [quest]= { d = details, o = objectives, p = progress, c = completion, t }   the quest's dialog, as the
--                   game shows it ($N / $C / $R for your name / class / race, like the game's own texts)
--   qgreet  ["c123" / "o123"] = { x = text, t }                            the greeting above an NPC's quest list
-- Also, when Command Center isn't there to do it: loot, vendors, npc names / levels, object names,
-- item names, spots (its CommandCenterCollect layout, so the build merges both the same way).
-- Never: anything about other players, chat, or your settings. Off with Options > Advanced >
-- "Help fill the database" (the same switch as Collect.lua).
local Q = Questicus
local L = Q.L
local D, QS = Q.Data, Q.Quests
local S = Q.Secret
local R = {}
Q.Record = R

local SPOT_NEAR, SPOT_MAX = 15, 40
local KEYS = { "qdiff", "vendx", "vdiff", "gold", "skinl", "fishl", "gathl", "taxi", "trn", "qinfo", "qoff", "qmiss", "qrep", "area", "enc", "rare",
  "oskill", "itemx", "ctype", "loot", "vend", "npc", "obj", "sp", "item", "recentR", "qtext", "qgreet" }

local function on() return Q.db and Q.db.collect ~= false end
local function db()
  QuesticusCollect = type(QuesticusCollect) == "table" and QuesticusCollect or {}
  local c = QuesticusCollect
  for _, k in ipairs(KEYS) do if type(c[k]) ~= "table" then c[k] = {} end end
  return c
end
R.db = db
local function clean(v) if v == nil or S(v) then return nil end return v end

-- ForeverDB's own collector (DBCollector, the ForeverDB_Collector folder that ships with ForeverDB) does the
-- collecting for everything it covers: loot, vendors, npc / object / item names, spots, money per kill and
-- skinning. With it there, Questicus records none of those (so nothing is counted twice) and keeps only its
-- own tables (quest details and texts, flight masters, trainers, respawns, areas ...).
local function dbCollector()
  local c = rawget(_G, "DBCollector")
  if type(c) == "table" and c.TakeOver then
    if not (c.takeover and c.takeover.questicus) then c:TakeOver("questicus") end
    return c
  end
end
R.dbCollector = dbCollector

-- Command Center's Collector records loot / vendors / npcs itself: counts aren't doubled
local function ccRecords()
  if dbCollector() then return true end
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("CommandCenter")
  if loaded == nil and IsAddOnLoaded then loaded = IsAddOnLoaded("CommandCenter") end
  return loaded and type(CommandCenterCollect) == "table"
end
R.ccRecords = ccRecords

local function here()
  if not (C_Map and C_Map.GetBestMapForUnit) then return end
  local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
  m = ok and clean(m)
  if not m then return end
  local ok2, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
  if not ok2 or not pos then return m end
  local x, y = pos.x, pos.y
  if pos.GetXY then x, y = pos:GetXY() end
  if not x or S(x) or x <= 0 or y <= 0 then return m end
  return m, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5)
end
R.here = here

local function addSpot(list, x, y, max)
  if #list >= (max or SPOT_MAX) * 2 then return false end
  for j = 1, #list - 1, 2 do
    if math.abs(list[j] - x) <= SPOT_NEAR and math.abs(list[j + 1] - y) <= SPOT_NEAR then return false end
  end
  list[#list + 1], list[#list + 2] = x, y
  return true
end
local function noteSpot(key)
  local m, x, y = here()
  if not (m and x) then return end
  local sp = db().sp
  sp[key] = sp[key] or {}
  sp[key][m] = sp[key][m] or {}
  addSpot(sp[key][m], x, y)
end

local function kindId(guid)
  guid = clean(guid)
  local kind, id = Q.ParseGUID(guid)
  if not id then return end
  if kind == "Creature" or kind == "Vehicle" then return "c", id end
  if kind == "GameObject" then return "o", id end
  if kind == "Item" then return "i", nil end
end

-- ------------------------------------------------------------------ items
local pendingItems = {}
local function itemDetails(id)
  if not Q.ENGLISH then return end           -- (names: ForeverDB's are English)
  if not id or (D:Item(id) and db().itemx[id] == nil and D:Item(id)[1]) then return end   -- ForeverDB has it
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not getInfo then return end
  local ok, name, _, q, ilvl, req, _, _, stack, loc, _, sell, cls, sub = pcall(getInfo, id)
  if not ok or not name or S(name) then pendingItems[id] = true return end
  db().itemx[id] = { name, clean(q), clean(ilvl), clean(req), clean(cls), clean(sub), clean(loc), clean(sell), clean(stack) }
end
Q:On("GET_ITEM_INFO_RECEIVED", function(id)
  if id and pendingItems[id] and on() then pendingItems[id] = nil; pcall(itemDetails, id) end
end)
local function noteItem(link)
  link = clean(link)
  if type(link) ~= "string" then return end
  local id = tonumber(link:match("item:(%d+)"))
  if not id then return end
  if not ccRecords() and Q.ENGLISH then
    local name = link:match("%[(.-)%]")
    if name and name ~= "" then
      local e = db().item[id]
      if not e or e[1] ~= name then db().item[id] = { name, e and e[2] } end
    end
  end
  pcall(itemDetails, id)
  return id
end
R.noteItem = noteItem

-- ------------------------------------------------------------------ creatures
local CLS = { worldboss = 3, rareelite = 2, elite = 1, rare = 4, normal = 0, trivial = 0, minus = 0 }
local function noteUnit(unit)
  if not (UnitExists and UnitExists(unit)) or (UnitIsPlayer and UnitIsPlayer(unit)) then return end
  local kind, id = kindId(UnitGUID(unit))
  if kind ~= "c" then return end
  local c = db()
  local okT, ct = pcall(UnitCreatureType, unit)
  local okF, fam = pcall(UnitCreatureFamily or function() end, unit)
  ct, fam = okT and clean(ct) or nil, okF and clean(fam) or nil
  if ct and Q.ENGLISH then c.ctype[id] = { ct, fam } end
  local cls = clean(UnitClassification and UnitClassification(unit))
  -- rares: when and where seen (one sighting per 10 minutes)
  if cls == "rare" or cls == "rareelite" then
    local m, x, y = here()
    if m and x then
      local l = c.rare[id] or {}
      local last = l[#l]
      if not last or time() - (last[1] or 0) > 600 then
        l[#l + 1] = { time(), m, x, y }
        while #l > 50 do table.remove(l, 1) end
        c.rare[id] = l
      end
    end
  end
  local name, lvl = clean(UnitName(unit)), clean(UnitLevel(unit))
  -- another language: the name is learned for this client (D.LearnName), never put in the database
  -- (ForeverDB is English); only levels and the like are recorded, for an NPC it already has
  if not Q.ENGLISH then
    D.LearnName("c", id, name)
    if ccRecords() or not c.npc[id] then return id end
    name = c.npc[id][1]
  end
  if ccRecords() then return id end
  if not name or name == "" or name == UNKNOWNOBJECT then return id end
  local e = c.npc[id] or {}
  e[1] = name
  if lvl and lvl > 0 then
    e[2] = (e[2] and math.min(e[2], lvl)) or lvl
    e[3] = (e[3] and math.max(e[3], lvl)) or lvl
  end
  if cls and CLS[cls] then e[4] = CLS[cls] end
  local r = clean(UnitReaction and UnitReaction(unit, "player")); if r then e[5] = r end
  c.npc[id] = e
  return id
end
R.noteUnit = noteUnit

-- ------------------------------------------------------------------ loot: money, skinning, fishing, gathering
local lastSpell, lastSpellAt = nil, 0
local SKIN = { Skinning = "skin", ["Herb Gathering"] = "herb", Mining = "mine", Disenchant = "dis", Fishing = "fish" }
Q:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
  if unit ~= "player" or not spellID or S(spellID) then return end
  local nm = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)) or (GetSpellInfo and GetSpellInfo(spellID))
  if nm and SKIN[nm] then lastSpell, lastSpellAt = SKIN[nm], GetTime() end
end)
local lastUsedItem, lastUsedAt
if C_Container and C_Container.UseContainerItem then
  hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
    local ok, i = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if ok and type(i) == "table" and clean(i.itemID) then lastUsedItem, lastUsedAt = i.itemID, GetTime() end
  end)
end

local function seen(guid)
  local c = db()
  local now = time()
  if c.recentR[guid] and now - c.recentR[guid] < 900 then return true end
  c.recentR[guid] = now
  return false
end
local function prune()
  local c = db()
  local now = time()
  for g, t in pairs(c.recentR) do if now - t >= 900 then c.recentR[g] = nil end end
end

local function moneyOf(slot)
  -- the copper in a money slot, from its text ("1 Silver 23 Copper")
  local ok, _, txt = pcall(GetLootSlotInfo, slot)
  txt = ok and clean(txt) or nil
  if type(txt) ~= "string" then return end
  local function n(word) return tonumber(txt:match("(%d+)%s*" .. word)) or 0 end
  local g = n("Gold") * 10000 + n("Silver") * 100 + n("Copper")
  return g > 0 and g or nil
end

local function onLoot()
  if not on() or not GetNumLootItems then return end
  local n = GetNumLootItems() or 0
  if n == 0 then return end
  local c = db()
  local fishing = IsFishingLoot and IsFishingLoot()
  local spell = (GetTime() - lastSpellAt < 4) and lastSpell or nil
  local m = here()
  local corpses, copper, items = {}, {}, {}   -- per source guid
  for slot = 1, n do
    local link = GetLootSlotLink and clean(GetLootSlotLink(slot))
    local id = noteItem(link)
    local typ = GetLootSlotType and GetLootSlotType(slot)
    local okS, a1, a2, a3, a4, a5, a6 = pcall(GetLootSourceInfo, slot)
    local src = okS and { a1, a2, a3, a4, a5, a6 } or {}
    if fishing then
      if id and m then
        local f = c.fishl[m] or { n = 0, i = {} }
        local okQ, _, _, qty = pcall(GetLootSlotInfo, slot)
        f.i[id] = (f.i[id] or 0) + (okQ and clean(qty) or 1)
        c.fishl[m] = f
      end
    else
      for k = 1, #src, 2 do
        local guid, qty = clean(src[k]), clean(src[k + 1])
        if guid then
          corpses[guid] = true
          if typ == 2 or (LOOT_SLOT_MONEY and typ == LOOT_SLOT_MONEY) then
            copper[guid] = (copper[guid] or 0) + (tonumber(qty) or moneyOf(slot) or 0)
          elseif id then
            items[guid] = items[guid] or {}
            items[guid][id] = (items[guid][id] or 0) + (tonumber(qty) or 1)
          end
        end
      end
    end
  end
  if fishing then
    if m then c.fishl[m] = c.fishl[m] or { n = 0, i = {} }; c.fishl[m].n = c.fishl[m].n + 1 end
    return
  end
  for guid in pairs(corpses) do
    local kind, sid = kindId(guid)
    if kind and sid and not seen(guid .. (spell or "")) then
      if kind == "c" and spell == "skin" then
        if not dbCollector() then
          local e = c.skinl[sid] or { n = 0, i = {} }
          e.n = e.n + 1
          for it, q in pairs(items[guid] or {}) do e.i[it] = (e.i[it] or 0) + q end
          c.skinl[sid] = e
        end
      elseif kind == "c" then
        if not dbCollector() then
          local g = c.gold[sid] or { n = 0, c = 0 }
          g.n = g.n + 1
          local cp = copper[guid]
          if cp and cp > 0 then
            g.c = g.c + cp
            g.lo = g.lo and math.min(g.lo, cp) or cp
            g.hi = g.hi and math.max(g.hi, cp) or cp
          end
          c.gold[sid] = g
        end
        if not ccRecords() then
          local e = c.loot["c:" .. sid] or { n = 0, i = {} }
          e.n = e.n + 1
          for it, q in pairs(items[guid] or {}) do e.i[it] = (e.i[it] or 0) + q end
          c.loot["c:" .. sid] = e
        end
        noteSpot("c:" .. sid)
      elseif kind == "o" then
        if not ccRecords() then
          local key = "o:" .. sid
          local e = c.loot[key] or { n = 0, i = {} }
          e.n = e.n + 1
          for it, q in pairs(items[guid] or {}) do e.i[it] = (e.i[it] or 0) + q end
          c.loot[key] = e
          local nm = GameTooltipTextLeft1 and GameTooltip:IsShown() and clean(GameTooltipTextLeft1:GetText())
          if nm and nm ~= "" then c.obj[sid] = { nm } end
        end
        noteSpot("o:" .. sid)
      end
    end
  end
end
R.onLoot = onLoot
local lootDone = false   -- one read per loot window (LOOT_OPENED can come twice)
Q:On("LOOT_OPENED", function() if lootDone then return end lootDone = true; pcall(onLoot) end)
Q:On("LOOT_CLOSED", function() lootDone = false end)
Q:On("PLAYER_ENTERING_WORLD", function() lootDone = false end)

-- ------------------------------------------------------------------ flight masters
local function npcId(unit)
  local kind, id = kindId(UnitGUID and UnitGUID(unit or "npc"))
  if kind == "c" then return id end
end
Q:On("TAXIMAP_OPENED", function()
  if not on() or not NumTaxiNodes or not Q.ENGLISH then return end   -- (kept by the nodes' English names)
  pcall(function()
    local id = npcId("npc")
    if not id then return end
    noteUnit("npc"); noteSpot("c:" .. id)
    local e = { t = time(), nodes = {} }
    for i = 1, NumTaxiNodes() do
      local name = clean(TaxiNodeName(i))
      local typ = TaxiNodeGetType and clean(TaxiNodeGetType(i))
      if name then
        if typ == "CURRENT" then e.at = name end
        local x, y = TaxiNodePosition(i)
        e.nodes[name] = { clean(TaxiNodeCost and TaxiNodeCost(i)) or 0, x and math.floor(x * 1000 + 0.5), y and math.floor(y * 1000 + 0.5), typ }
      end
    end
    db().taxi[id] = e
  end)
end)

-- ------------------------------------------------------------------ trainers
-- the trainer's list fills in after the window opens (TRAINER_UPDATE), and the window hides spells
-- you can't learn yet / already know: show them all while reading, then put the filters back
local ignoreUntil = 0
local function readTrainer()
  if not on() or not GetNumTrainerServices or not Q.ENGLISH then return end   -- (kept by English names)
  local restore = {}
  if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    for _, k in ipairs({ "available", "unavailable", "used" }) do
      local ok, v = pcall(GetTrainerServiceTypeFilter, k)
      if ok and not v then restore[#restore + 1] = k; pcall(SetTrainerServiceTypeFilter, k, 1) end
    end
  end
  local ok, err = pcall(function()
      local id = npcId("npc")
      if not id then R.lastTrainer = { err = "no trainer unit" } return end
      noteUnit("npc"); noteSpot("c:" .. id)
      local list = {}
      -- a class trainer of yours: what each level's training costs (Gear.lua keeps money for it)
      local trade = IsTradeskillTrainer and IsTradeskillTrainer()
      -- (only YOUR class trainer: a weapon master, riding or pet trainer isn't a profession trainer either,
      -- and used to overwrite the class training costs Gear keeps money back for - known by the npc's title)
      local npcRec = Q.Data and Q.Data.NPC and Q.Data:NPC(id)
      local title = npcRec and type(npcRec[2]) == "string" and npcRec[2]:lower() or ""
      local cls = (Q.player.class or ""):lower()
      local mine = cls ~= "" and title:find(cls .. " trainer", 1, true) ~= nil
      local costs = (not trade and mine) and {} or nil
      local now = 0                         -- what you could learn right there
      for i = 1, GetNumTrainerServices() do
        local name, sub, cat = GetTrainerServiceInfo(i)
        name = clean(name)
        if name then
          local okC, cost = pcall(GetTrainerServiceCost, i)
          local okL, lvl = pcall(GetTrainerServiceLevelReq or function() end, i)
          -- (this client: name, "available" / "unavailable" / "used"; others: name, rank, that state)
          local STATES = { available = true, unavailable = true, used = true }
          local state, rankText = clean(cat), clean(sub)
          if rankText and STATES[rankText] then state, rankText = rankText, nil end
          if costs and okC and okL and clean(cost) and clean(lvl) and state ~= "used" then
            costs[lvl] = (costs[lvl] or 0) + cost
            if state == "available" then now = now + cost end
          end
          sub = rankText
          local okK, skill, rank = pcall(GetTrainerServiceSkillReq or function() end, i)
          list[name .. (sub and sub ~= "" and (" (" .. sub .. ")") or "")] = { okC and clean(cost) or nil, okL and clean(lvl) or nil,
            okK and clean(skill) or nil, okK and clean(rank) or nil }
        end
      end
      if next(list) then db().trn[id] = { t = time(), s = list, cls = (not trade and mine) and Q.player.class or nil } end
      if costs and (next(costs) or GetNumTrainerServices() > 0) and Q.char then Q.char.trainCost = costs; Q.char.trainCostAt = UnitLevel("player") end
      if costs and Q.char then Q.char.trainNow = now end
      R.lastTrainer = { id = id, n = GetNumTrainerServices(), saved = next(list) ~= nil }
  end)
  for _, k in ipairs(restore) do pcall(SetTrainerServiceTypeFilter, k, 0) end
  if #restore > 0 then ignoreUntil = GetTime() + 0.5 end      -- (our own filter changes update the list)
  if not ok then R.lastTrainer = { err = tostring(err) } end
end
Q:On("TRAINER_SHOW", function() Q.After(0.3, readTrainer); Q.After(1.5, readTrainer) end)
Q:On("TRAINER_UPDATE", function()
  if GetTime() < ignoreUntil then return end
  Q.Throttle("rec-trainer", 0.5, readTrainer)
end)

-- ------------------------------------------------------------------ quests: details, offers, missing ones, item starts, reputation
local function lvl() return UnitLevel and clean(UnitLevel("player")) or 0 end
-- ------------------------------------------------------------------ quest rewards: the game's numbers are the right ones
-- Everything recorded here is from WoW Forever itself, so it always wins over ForeverDB's base data
-- (old classic dumps). qinfo[quest]:
--   xl = { [player level] = XP the game showed }, xb = full XP (seen at a level with no grey penalty),
--   m = money, ch = choice items, rw = items you always get, lv = the quest's level in game.
-- qdiff[quest] = what the game showed vs what ForeverDB said, when they differ (for the database fixes).
R.ver = 0                                   -- bumped on every change (Quests.lua's reward cache)
local function penalty(qlvl, plvl)
  local diff = plvl - (qlvl or plvl)
  if diff >= 10 then return 0.1 elseif diff > 5 then return 1 - 0.2 * (diff - 5) end
  return 1
end
local function maxLevel()
  return (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()) or (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
end
local function dbBase(qid)                  -- ForeverDB's base rewards (qrw: money, full XP, choices, fixed)
  return D.db and D.db.qrw and D.db.qrw[qid]
end
local function questLevel(qid, e)
  if e and e.lv then return e.lv end
  local f = D.db and D.db.qinfo and D.db.qinfo[qid]
  if f and f.lv then return f.lv end
  local q = D:Quest(qid)
  return q and q[2]
end
local function sameList(a, b)
  a, b = a or {}, b or {}
  if #a ~= #b then return false end
  local set = {}
  for _, v in ipairs(a) do set[v] = true end
  for _, v in ipairs(b) do if not set[v] then return false end end
  return true
end

-- save what the game said about a quest's rewards; xp / money / items may be nil (not known here)
function R.SaveReward(qid, xp, money, choices, fixed, qlvl)
  if not on() or not qid or qid == 0 then return end
  local c = db()
  c.qdiff = type(c.qdiff) == "table" and c.qdiff or {}
  local e = c.qinfo[qid] or {}
  local l = lvl()
  local changed = false
  if qlvl and qlvl > 0 and e.lv ~= qlvl then e.lv = qlvl; changed = true end
  local ql = questLevel(qid, e)
  local base = dbBase(qid)
  local diff = c.qdiff[qid] or {}
  if xp and l > 0 and l < maxLevel() then                -- at the level cap quests give no XP: says nothing
    e.xl = e.xl or {}
    if e.xl[l] ~= xp then e.xl[l] = xp; changed = true end
    e.xp = xp
    if penalty(ql, l) == 1 and e.xb ~= xp then e.xb = xp; changed = true end
    local full = e.xb or (penalty(ql, l) > 0.1 and math.floor(xp / penalty(ql, l) + 0.5)) or nil
    if base and base[2] and full and math.abs(base[2] - full) > math.max(5, full * 0.05) then
      diff.xp = { full, base[2], l }
    end
  end
  if money then
    if e.m ~= money then e.m = money; changed = true end
    if base and (base[1] or 0) ~= money then diff.m = { money, base[1] or 0 } end
    if not base and money > 0 then diff.m = { money, 0 } end
  end
  if choices then
    if not sameList(e.ch, choices) then e.ch = choices; changed = true end
    if base and not sameList(base[3], choices) then diff.ch = { choices, base[3] or {} } end
  end
  if fixed then
    if not sameList(e.rw, fixed) then e.rw = fixed; changed = true end
    if base and not sameList(base[4], fixed) then diff.rw = { fixed, base[4] or {} } end
  end
  c.qinfo[qid] = e
  if next(diff) then diff.t = time(); c.qdiff[qid] = diff end
  if changed then R.ver = R.ver + 1 end
end

-- the reward items in the quest window that's open (nil if any hasn't loaded yet: never save half a list)
local function windowItems(kind, count)
  local list = {}
  for i = 1, count or 0 do
    local link = clean(GetQuestItemLink and GetQuestItemLink(kind, i))
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if not id then return nil end
    noteItem(link)
    list[#list + 1] = id
  end
  return list
end
local function fromWindow()
  local qid = clean(GetQuestID and GetQuestID())
  if not qid or qid == 0 then return end
  local xp = clean(GetRewardXP and GetRewardXP())
  local mo = clean(GetRewardMoney and GetRewardMoney())
  local ch = windowItems("choice", clean(GetNumQuestChoices and GetNumQuestChoices()) or 0)
  local rw = windowItems("reward", clean(GetNumQuestRewards and GetNumQuestRewards()) or 0)
  R.SaveReward(qid, xp, mo, ch, rw)
  return qid
end
Q:On("QUEST_COMPLETE", function() if on() then pcall(fromWindow) end end)

-- ------------------------------------------------------------------ quest dialog
-- Every text a quest window shows (offer, objectives, "have you got them?", turn-in) and the greeting above an
-- NPC's quest list, so ForeverDB has WoW Forever's own words (also for quests no other database has).
-- Your name, class and race go back to the game's $N / $C / $R, so nothing about you is kept.
local function plain(s)
  return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end
local function generic(text)
  text = clean(text)
  if type(text) ~= "string" or text == "" then return nil end
  -- (whole words: "force" has no orc in it, "damage" no mage; an s may follow - orcs, mages)
  local function swap(word, tag)
    word = clean(word)
    if type(word) == "string" and #word > 1 then
      for _, w in ipairs({ { word, tag }, { word:upper(), tag:upper() }, { word:lower(), tag:lower() } }) do
        text = text:gsub("%f[%w\128-\255]" .. plain(w[1]) .. "([sS]?)%f[^%w\128-\255]", (w[2]:gsub("%%", "%%%%")) .. "%1")
      end
    end
  end
  swap(UnitName and UnitName("player"), "$N")
  swap(UnitClass and UnitClass("player"), "$C")
  swap(UnitRace and UnitRace("player"), "$R")
  return text
end
local function saveText(field, text)
  if not Q.ENGLISH then return end            -- ForeverDB's quest text is English
  local qid = clean(GetQuestID and GetQuestID())
  text = generic(text)
  if not qid or qid == 0 or not text then return end
  local c = db()
  local e = c.qtext[qid] or {}
  if e[field] ~= text then
    e[field], e.t = text, time()
    c.qtext[qid] = e
  end
end
local function saveGreeting(text)
  if not Q.ENGLISH then return end
  text = generic(text)
  local kind, id = kindId(UnitGUID and UnitGUID("npc"))
  if not text or not id or (kind ~= "c" and kind ~= "o") then return end
  local c = db()
  local key = kind .. id
  if not (c.qgreet[key] and c.qgreet[key].x == text) then c.qgreet[key] = { x = text, t = time() } end
end
Q:On("QUEST_DETAIL", function()
  if not on() then return end
  pcall(function()
    saveText("d", GetQuestText and GetQuestText())
    saveText("o", GetObjectiveText and GetObjectiveText())
  end)
end)
Q:On("QUEST_PROGRESS", function()
  if on() then pcall(saveText, "p", GetProgressText and GetProgressText()) end
end)
Q:On("QUEST_COMPLETE", function()
  if on() then pcall(saveText, "c", GetRewardText and GetRewardText()) end
end)
Q:On("QUEST_GREETING", function()
  if on() then pcall(saveGreeting, GetGreetingText and GetGreetingText()) end
end)

-- the quest log: every quest in it, at your level (XP and money; the level the game gives it)
local function logIndex(qid)
  return C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)
end
function R.LogXP(qid)
  if not (GetQuestLogRewardXP and logIndex(qid)) then return end
  local ok, xp = pcall(GetQuestLogRewardXP, qid)
  xp = ok and clean(xp)
  return type(xp) == "number" and xp or nil
end
function R.LogMoney(qid)
  if not (GetQuestLogRewardMoney and logIndex(qid)) then return end
  local ok, m = pcall(GetQuestLogRewardMoney, qid)
  m = ok and clean(m)
  return type(m) == "number" and m or nil
end
local function scanLog()
  if not on() or not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return end
  for i = 1, C_QuestLog.GetNumQuestLogEntries() do
    local info = C_QuestLog.GetInfo(i)
    local qid = info and not info.isHeader and clean(info.questID)
    if qid and qid > 0 then
      R.SaveReward(qid, R.LogXP(qid), R.LogMoney(qid), nil, nil, clean(info.level))
    end
  end
end
R.ScanLog = scanLog
Q:On("QUEST_LOG_UPDATE", function() Q.Throttle("rec-log", 2, function() pcall(scanLog) end) end)
Q:On("PLAYER_LEVEL_UP", function() Q.After(2, function() pcall(scanLog) end) end)

-- what the game says a quest gives a player of level plvl: live from the quest log, else recorded
-- in game (this account, then everyone's through ForeverDB's qinfo). nil = the game never said.
function R.GameXP(qid, plvl)
  if plvl == lvl() then
    local live = R.LogXP(qid)
    if live and (live > 0 or plvl >= maxLevel()) then return live end
  end
  local own = QuesticusCollect and QuesticusCollect.qinfo and QuesticusCollect.qinfo[qid]
  if own and own.xl and own.xl[plvl] then return own.xl[plvl] end
  local a = QuesticusCollect and QuesticusCollect.qact and QuesticusCollect.qact[qid]
  if a and a.lv == plvl and a.xp and a.xp > 0 then return a.xp end
  local ql = questLevel(qid, own)
  local full = own and own.xb
  local shared = D.db and D.db.qinfo and D.db.qinfo[qid]
  if not full and shared then full = shared.xb end
  if not full and own and own.xl then          -- seen at a grey level only: work back from it
    for l, x in pairs(own.xl) do
      local p = penalty(ql, l)
      if p > 0.1 then full = math.floor(x / p + 0.5) break end
    end
  end
  if not full and a and a.xp and a.xp > 0 and a.lv and penalty(ql, a.lv) > 0.1 then
    full = math.floor(a.xp / penalty(ql, a.lv) + 0.5)
  end
  if full then return math.floor(full * penalty(ql, plvl)) end
end
function R.GameMoney(qid)
  local live = R.LogMoney(qid)
  if live then return live end
  local own = QuesticusCollect and QuesticusCollect.qinfo and QuesticusCollect.qinfo[qid]
  if own and own.m then return own.m end
  local a = QuesticusCollect and QuesticusCollect.qact and QuesticusCollect.qact[qid]
  if a and a.money and (not a.lv or a.lv < maxLevel()) then return a.money end
  local shared = D.db and D.db.qinfo and D.db.qinfo[qid]
  if shared and shared.m then return shared.m end
end
-- reward items the game showed (choices, fixed); nil when never seen
function R.GameItems(qid)
  local own = QuesticusCollect and QuesticusCollect.qinfo and QuesticusCollect.qinfo[qid]
  local shared = D.db and D.db.qinfo and D.db.qinfo[qid]
  local ch = (own and own.ch) or (shared and shared.ch)
  local rw = (own and own.rw) or (shared and shared.rw)
  return ch, rw
end

Q:On("QUEST_DETAIL", function()
  if not on() then return end
  pcall(function()
    local qid = fromWindow()
    if not qid then return end
    local e = db().qinfo[qid] or {}
    local o = Q.ENGLISH and generic(GetObjectiveText and GetObjectiveText())
    if o and o ~= "" then e.o = o end
    local g = clean(GetSuggestedGroupNum and GetSuggestedGroupNum()); if g and g > 0 then e.grp = g end
    local l = lvl()
    if l > 0 then e.minlv = e.minlv and math.min(e.minlv, l) or l end
    -- no one to talk to, and an item just used: the item starts it
    if not (UnitExists and (UnitExists("questnpc") or UnitExists("npc"))) and lastUsedItem and GetTime() - (lastUsedAt or 0) < 5 then
      e.item = lastUsedItem
    end
    db().qinfo[qid] = e
  end)
end)

local function offered(npc, list)
  local c = db()
  local l = lvl()
  c.qoff[npc] = c.qoff[npc] or {}
  local set = {}
  for _, q in ipairs(list) do
    local id = clean(q.questID)
    if id then
      set[id] = true
      local cur = c.qoff[npc][id]
      c.qoff[npc][id] = (cur and l > 0) and math.min(cur, l) or (l > 0 and l or cur or 0)
    end
  end
  -- the database's quests for this NPC that it didn't offer, though it says you could take them
  -- now (every one, not just the route's: Quests.lua's qna has those)
  if QS and QS.pool and QS.Available then
    local key = Q.UnitKey and Q.UnitKey("npc")
    for _, qid in ipairs(QS.pool) do
      if not set[qid] and QS:Available(qid) and not QS.Moving(qid) then
        local info = QS:Info(qid)
        for _, k in ipairs(info and info.givers or {}) do
          if k == key then
            c.qmiss[qid] = c.qmiss[qid] or {}
            c.qmiss[qid][npc] = l
            break
          end
        end
      end
    end
  end
end
Q:On("GOSSIP_SHOW", function()
  if not on() then return end
  pcall(function()
    local id = npcId("npc")
    if not id then return end
    noteUnit("npc"); noteSpot("c:" .. id)
    if C_GossipInfo and C_GossipInfo.GetAvailableQuests then
      offered(id, C_GossipInfo.GetAvailableQuests() or {})
      -- an NPC with quests: its gossip text is the greeting above them
      local av, ac = C_GossipInfo.GetAvailableQuests() or {}, C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}
      if (#av > 0 or #ac > 0) and C_GossipInfo.GetText then saveGreeting(C_GossipInfo.GetText()) end
    end
  end)
end)

-- reputation for a quest: the faction lines right after handing it in
local lastTurnIn, lastTurnInAt
Q:On("QUEST_TURNED_IN", function(qid, xp, money)
  lastTurnIn, lastTurnInAt = qid, GetTime()
  -- the money really received (not the XP: a level-up from this very quest makes the level wrong;
  -- the reward window just before has the XP at the right level)
  if on() and qid and not S(qid) and lvl() < maxLevel() then
    pcall(R.SaveReward, qid, nil, clean(money))
  end
end)
local REP = FACTION_STANDING_INCREASED and FACTION_STANDING_INCREASED:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
Q:On("CHAT_MSG_COMBAT_FACTION_CHANGE", function(msg)
  if not (on() and Q.ENGLISH and REP and lastTurnIn and GetTime() - (lastTurnInAt or 0) < 3) or S(msg) then return end
  local fac, amt = msg:match(REP)
  if fac and tonumber(amt) then
    local c = db()
    c.qrep[lastTurnIn] = c.qrep[lastTurnIn] or {}
    c.qrep[lastTurnIn][fac] = tonumber(amt)
  end
end)

-- ------------------------------------------------------------------ places: subzone names, encounters
local function noteArea()
  if not on() or not Q.ENGLISH then return end
  local sub = clean(GetSubZoneText and GetSubZoneText())
  if not sub or sub == "" then return end
  local m, x, y = here()
  if not (m and x) then return end
  local c = db()
  c.area[m] = c.area[m] or {}
  c.area[m][sub] = c.area[m][sub] or {}
  addSpot(c.area[m][sub], x, y, 60)
end
for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
  Q:On(ev, function() pcall(noteArea) end)
end
Q:On("ENCOUNTER_START", function(eid, name)
  if not on() or not Q.ENGLISH or S(eid) or not eid then return end
  local _, _, _, _, _, _, _, inst = GetInstanceInfo()
  db().enc[eid] = { clean(name), clean(inst), (here()) }
end)

-- ------------------------------------------------------------------ creatures you meet, objects in front of you
Q:On("PLAYER_TARGET_CHANGED", function() if on() then pcall(noteUnit, "target") end end)
local lastMo = 0
Q:On("UPDATE_MOUSEOVER_UNIT", function()
  if not on() or GetTime() - lastMo < 0.25 then return end
  lastMo = GetTime()
  pcall(noteUnit, "mouseover")
end)
Q:On("NAME_PLATE_UNIT_ADDED", function(unit)
  if not on() or type(unit) ~= "string" or S(unit) then return end
  -- (rares and creature types only: a nameplate is too far away for a spot)
  pcall(function()
    local cls = clean(UnitClassification and UnitClassification(unit))
    if cls == "rare" or cls == "rareelite" then noteUnit(unit) end
  end)
end)

-- the soft-targeted object (Soft.lua finds it): its spot, name and the skill it needs
local objAcc = 0
local objFrame = Q.Worker()
objFrame:SetScript("OnUpdate", function(_, el)
  objAcc = objAcc + el
  if objAcc < 1 then return end
  objAcc = 0
  if not on() or not Q.Soft then return end
  pcall(function()
    if not Q.Soft.Find() then return end
    local unit = Q.Soft.Unit() or "softinteract"
    local kind, oid = kindId(UnitGUID and UnitGUID(unit))
    if kind ~= "o" then return end
    local inR = UnitIsInInteractRange and clean(UnitIsInInteractRange(unit))
    if inR then noteSpot("o:" .. oid) end              -- within reach: close enough for a spot
    local c = db()
    local name = clean(UnitName(unit))
    if not Q.ENGLISH then D.LearnName("o", oid, name); name = nil end
    if name and name ~= "" and not ccRecords() then c.obj[oid] = { name } end
    if not c.oskill[oid] and C_TooltipInfo and C_TooltipInfo.GetUnit then
      local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
      for _, l in ipairs(ok and data and data.lines or {}) do
        local t = clean(l.leftText)
        local prof, need
        if type(t) == "string" then prof, need = t:match("^Requires ([%a ]+) %((%d+)%)") end
        if prof then c.oskill[oid] = { prof, tonumber(need) } break end
      end
    end
  end)
end)

-- ------------------------------------------------------------------ vendors (when Command Center isn't recording them)
-- everything a vendor sells, with what it costs and what it takes to buy it - recorded every visit,
-- Command Center or not (vendx), and the plain list in Command Center's layout when it isn't there:
--   vendx[npc] = { t, i = { [item] = { p = copper, s = stack, n = limited count, c = { {item or "cur:id",
--     amount}, ... } other costs, r = { "Requires ..." tooltip lines: reputation, level, skill, class },
--     u = false when you can't buy / use it } } }
-- vdiff[npc][item] = { what changed, before, now } when a visit shows something else than the
-- database (ForeverDB vendx) or the last visit
local function merchantRow(i)
  local price, stack, avail, ext, usable, purch
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local ok, t = pcall(C_MerchantFrame.GetItemInfo, i)
    if ok and type(t) == "table" then
      price, stack, avail, ext, usable, purch = t.price, t.stackCount, t.numAvailable, t.hasExtendedCost, t.isUsable, t.isPurchasable
    end
  elseif GetMerchantItemInfo then
    local _, _, p, st, a, u, e = GetMerchantItemInfo(i)
    price, stack, avail, usable, ext = p, st, a, u, e
  end
  local row = { p = clean(price) or 0, s = clean(stack) or 1 }
  avail = clean(avail)
  if avail and avail > 0 then row.n = avail end
  -- other costs: tokens, marks, items
  if clean(ext) and GetMerchantItemCostInfo then
    local okN, n = pcall(GetMerchantItemCostInfo, i)
    if okN and clean(n) then
      row.c = {}
      for k = 1, n do
        local ok2, tex, amount, link, curName = pcall(GetMerchantItemCostItem, i, k)
        if ok2 and clean(amount) then
          local what
          link = clean(link)
          if type(link) == "string" then
            what = tonumber(link:match("item:(%d+)")) or (link:match("currency:(%d+)") and ("cur:" .. link:match("currency:(%d+)")))
          end
          what = what or clean(curName) or clean(tex)
          row.c[#row.c + 1] = { what, amount }
        end
      end
      if #row.c == 0 then row.c = nil end
    end
  end
  -- requirements as the tooltip says them (red lines: reputation, level, skill, class ...)
  if C_TooltipInfo and C_TooltipInfo.GetMerchantItem then
    local ok, data = pcall(C_TooltipInfo.GetMerchantItem, i)
    for _, l in ipairs(ok and data and data.lines or {}) do
      local txt = clean(l.leftText)
      if type(txt) == "string" and (txt:find("^Requires") or txt:find("^Classes:") or txt:find("^Races:")) then
        row.r = row.r or {}
        row.r[#row.r + 1] = txt
      end
    end
  end
  if clean(usable) == false or clean(purch) == false then row.u = false end
  return row
end
local function sameRow(a, b)
  if not (a and b) then return false end
  if a.p ~= b.p or (a.s or 1) ~= (b.s or 1) or a.n ~= b.n then return false end
  local function flat(t) local o = {} for _, v in ipairs(t or {}) do o[#o + 1] = tostring(v[1] or v) .. "x" .. tostring(v[2] or "") end table.sort(o) return table.concat(o, ",") end
  return flat(a.c) == flat(b.c) and table.concat(a.r or {}, "|") == table.concat(b.r or {}, "|")
end
local function onMerchant()
  if not on() then return end
  local id = npcId("npc")
  if not id then return end
  noteUnit("npc"); noteSpot("c:" .. id)
  local c = db()
  c.vendx = type(c.vendx) == "table" and c.vendx or {}
  c.vdiff = type(c.vdiff) == "table" and c.vdiff or {}
  local before = c.vendx[id] and c.vendx[id].i or {}
  local shared = D.db and D.db.vendx and D.db.vendx[id]
  local rows, list = {}, {}
  for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local item = noteItem(GetMerchantItemLink and GetMerchantItemLink(i))
    if item then
      local row = merchantRow(i)
      rows[item] = row
      list[item] = { row.p, row.s, row.n }
      -- different from the database or the last visit: noted for the database fixes
      local known = before[item] or (shared and shared[item])
      if known and not sameRow(known, row) then
        c.vdiff[id] = c.vdiff[id] or {}
        c.vdiff[id][item] = { t = time(), was = known, now = row }
      end
    end
  end
  if next(rows) then c.vendx[id] = { t = time(), i = rows }; D:VendorSeen(id, rows) end
  if next(list) and not ccRecords() then list.t = time(); c.vend[id] = list end
end
Q:On("MERCHANT_SHOW", function() Q.After(0.3, function() pcall(onMerchant) end) end)

Q:On("PLAYER_LOGIN", function()
  local c = db()
  local v, b
  if GetBuildInfo then v, b = GetBuildInfo() end
  c.build = tostring(v or "") .. "-" .. tostring(b or "")
  prune()
end)

-- how much there is
function R.Counts()
  local c = db()
  local out = {}
  for _, k in ipairs(KEYS) do
    if k ~= "recentR" then
      local n = 0
      for _ in pairs(c[k]) do n = n + 1 end
      out[k] = n
    end
  end
  return out
end
Q:Command("recorded", "what Questicus has recorded for the database", function()
  local n = R.Counts()
  local parts = {}
  for _, k in ipairs(KEYS) do if n[k] and n[k] > 0 then parts[#parts + 1] = k .. " " .. n[k] end end
  Q:Print(L["recorded: "] .. (#parts > 0 and table.concat(parts, ", ") or L["nothing yet"]) ..
    (dbCollector() and L[" (loot, vendors, npcs, money and skinning: ForeverDB's collector records those)"]
      or ccRecords() and L[" (loot and npcs: Command Center records those)"] or ""))
  local lt = R.lastTrainer
  if lt then
    Q:Print(lt.err and (L["last trainer: not read ("] .. lt.err .. ")") or
      L("last trainer: npc %d, %d abilities, %s", lt.id or 0, lt.n or 0, lt.saved and L["saved"] or L["nothing to save"]))
  end
end)
