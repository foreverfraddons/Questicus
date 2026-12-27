-- Secrets: WoW Forever's hidden quest chains, easter eggs and hidden collectibles. They're only routed
-- on a Completionist route (the setup survey / Options > Questing "Completionist"); every other route
-- leaves them out. What ForeverDB is missing for them (where the NPCs are, who gives what) is filled in
-- here from the players' guides, without overwriting anything the database already has.
--
-- Each chain: its quests (they get the level they're worth doing at, no category / repeatable filter),
-- what it needs first (Gate), tips shown with its NPCs and objects (DB.note, translated like any text),
-- and route tasks for the parts that aren't quests (an item to loot, an emote to use).
local Q = Questicus
local L = Q.L
local S = {}
Q.Secrets = S

-- the hidden chains the planner treats as secrets (no category / repeatable filter, their own level, only on a
-- Completionist route or in secrets mode) - a quest here is left out of the normal route
S.CHAINS = {
  alcaz = { name = "Alcaz Operative Insignia", quests = { 96335, 96337, 96376, 96377, 96379 } },
  sleepingbag = { name = "Cozy Sleeping Bag", quests = { 79007, 79008, 79192, 79980, 79974, 79975, 79976 } },
  torch = { name = "Night Watchman's Torch", quests = { 98372, 99267 }, level = 20 },
  dawnwaker = { name = "Dawn Waker", quests = { 93161, 97029 }, level = 20, needs = "torch" },
  slime = { name = "Excitable Slime", quests = { 97583 }, level = 1, got = 275682 },
  chicken = { name = "Prairie Chicken", quests = { 3861 }, level = 10, got = 11110 },
}
-- every secret for secrets mode (SecretsList.lua, from the research): key, name, reward, group, route (yes /
-- partly / notes), faction, class, minLevel, got (the item you end up with), quests, steps, solved = false
S.LIST = Q.SecretsList or {}
-- every quest a listed secret has: in secrets mode they skip the category / repeatable filters too
S.LISTED = {}
for _, e in ipairs(S.LIST) do
  for _, q in ipairs(e.quests or {}) do S.LISTED[q] = true end
  for _, s in ipairs(e.steps or {}) do if s.q then S.LISTED[s.q] = true end end
end
-- quests a secret lists in `hide` (SecretsExtra.lua: the Hyjal Veterans' first spirit, the Hyjal Wild Chicken):
-- their giver only shows up under conditions nobody has found yet - not offered on the route until they're in
-- your log (bug jobs T-0025 / T-0028); auto-accept still takes them when the giver does show up
S.HIDDEN = {}
for _, e in ipairs(S.LIST) do
  for _, q in ipairs(e.hide or {}) do S.HIDDEN[q] = e.key end
end
function S.HiddenGiver(id) return S.HIDDEN[id] ~= nil end
function S.Hidden(id)
  if S.HIDDEN[id] == nil then return false end
  local QS = Q.Quests
  return not (QS and ((QS.log and QS.log[id]) or (QS.done and QS.done[id])))
end
function S.Listed(id)
  if S.LISTED[id] then return true end
  -- (the library books' quests too: a book counts as a secret here)
  return Q.Books and Q.Books.Handles and Q.Books.Handles(id) or false
end
-- quest id -> the secret it belongs to; quest id -> the level it's routed at
S.QUESTS, S.LEVEL = {}, {}
for key, ch in pairs(S.CHAINS) do
  for _, q in ipairs(ch.quests) do
    S.QUESTS[q] = key
    if ch.level then S.LEVEL[q] = ch.level end
  end
end
-- versions of one quest: doing one does the others
S.SAME = { { 96376, 96377, 96379 }, { 98372, 99267 } }
S.NAMES = {}
for key, ch in pairs(S.CHAINS) do S.NAMES[key] = ch.name end

function S.Is(id) return S.QUESTS[id] end
-- secrets go on the route only on a Completionist route
-- secrets go on the route only on a Completionist route - or in secrets mode
function S.Wanted()
  if Q.char and Q.char.xmode then return true end
  return Q.WantExtra and Q.WantExtra("secrets") or false
end

-- ------------------------------------------------------------------ what you own
local TORCH, FEED = 280612, 11109
local function itemCount(it)
  local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(it, true)) or (GetItemCount and GetItemCount(it, true)) or 0
  return n or 0
end
-- the companions you have learned (user 2026-12-27: "you need to check when guiding players to pets, if they already have them learned"). The game
-- answers in several ways, and not each of them on every client: the journal's own list, how many of a kind you have, the old companion
-- list, and the line "Already known" in the item's tooltip. An item is matched with its companion by ForeverDB (bpitem, bpet)
local SPECIES = { [11110] = { 5004 } }       -- (the Chicken Egg isn't matched there)
local byItem, journal, journalAt, knows, asked = nil, nil, 0, {}, {}
local function now() return GetTime and GetTime() or 0 end
local function num(v) return type(v) == "number" and not Q.Secret(v) and v or nil end
local function speciesOf(it)
  if not byItem then
    local db = Q.Data and Q.Data.db
    if not (db and db.bpitem) then return SPECIES[it] end
    byItem = {}
    -- (one item can stand for two kinds: the Baby Crocolisk)
    for s, l in pairs(db.bpitem) do for _, i in ipairs(l) do byItem[i] = byItem[i] or {}; table.insert(byItem[i], s) end end
    for i, s in pairs(SPECIES) do byItem[i] = byItem[i] or s end
  end
  return byItem[it]
end
local function readJournal()
  local j, PJ = { s = {}, c = {}, p = {}, n = 0 }, C_PetJournal
  local function add(species, creature, spell)
    species, creature, spell = num(species), num(creature), num(spell)
    if species then j.s[species] = true end
    if creature then j.c[creature] = true end
    if spell then j.p[spell] = true end
    if species or creature or spell then j.n = j.n + 1 end
  end
  if PJ and PJ.GetOwnedPetIDs and PJ.GetPetInfoByPetID then
    local ok, ids = pcall(PJ.GetOwnedPetIDs)
    for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
      local r = { pcall(PJ.GetPetInfoByPetID, id) }
      if r[1] then add(r[2], r[12]) end
    end
  end
  if type(GetNumCompanions) == "function" and type(GetCompanionInfo) == "function" then
    local ok, n = pcall(GetNumCompanions, "CRITTER")
    for i = 1, ok and num(n) or 0 do
      local ok2, creature, _, spell = pcall(GetCompanionInfo, "CRITTER", i)
      if ok2 then add(nil, creature, spell) end
    end
  end
  return j
end
-- (nothing in it yet, right after login: asked again)
local function theJournal()
  if not journal or journal.n == 0 and now() - journalAt > 5 then journal, journalAt = readJournal(), now() end
  return journal
end
local function collected(species)
  local f = species and C_PetJournal and C_PetJournal.GetNumCollectedInfo
  if not f then return false end
  local ok, n = pcall(f, species)
  return ok and (num(n) or 0) > 0
end
local KNOWN
local function saysKnown(it)
  local TI = C_TooltipInfo
  if not (TI and TI.GetItemByID) then return false end
  if KNOWN == nil then
    -- ("Collected (1/3)", in the client's language)
    local t = type(ITEM_PET_KNOWN) == "string" and ITEM_PET_KNOWN ~= "" and ITEM_PET_KNOWN
    KNOWN = t and "^" .. t:gsub("%%%d?%$?d", "\1"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\1", "(%%d+)") .. "$" or false
  end
  local ok, tip = pcall(TI.GetItemByID, it)
  for _, l in ipairs(ok and type(tip) == "table" and type(tip.lines) == "table" and tip.lines or {}) do
    local s = type(l) == "table" and l.leftText
    if type(s) == "string" and not Q.Secret(s) then
      if s == ITEM_SPELL_KNOWN then return true end
      local n = KNOWN and tonumber((s:match(KNOWN)))
      if n and n > 0 then return true end
    end
  end
  return false
end
local function learned(it)
  local db = Q.Data and Q.Data.db
  local row = db and db.item and db.item[it]
  local kinds = speciesOf(it)
  -- (companions and mounts)
  if not kinds and not (row and row[5] == 15 and (row[6] == 2 or row[6] == 5)) then return false end
  for _, species in ipairs(kinds or {}) do
    if collected(species) then return true end
    local j, b = theJournal(), db and db.bpet and db.bpet[species]
    if j.s[species] or b and (j.c[b[1]] or j.p[b[2]]) then return true end
    if b and b[2] and (IsSpellKnown and IsSpellKnown(b[2]) or IsPlayerSpell and IsPlayerSpell(b[2])) then return true end
  end
  return saysKnown(it)
end
-- (a yes is kept until you lose one, a no for a while: a route asks for all of them many times)
function S.Learned(it)
  if knows[it] then return true end
  if asked[it] and now() - asked[it] < 10 then return false end
  if learned(it) then knows[it] = true return true end
  asked[it] = now()
  return false
end
local function forget() journal, knows, asked = nil, {}, {} end
for _, e in ipairs({ "NEW_PET_ADDED", "NEW_MOUNT_ADDED", "COMPANION_LEARNED", "COMPANION_UNLEARNED", "PET_JOURNAL_PET_DELETED", "PET_JOURNAL_PET_REVOKED", "PET_JOURNAL_PET_RESTORED" }) do Q:On(e, forget) end
-- (the list came, or changed: a route made before it knew them is worked out again)
local had
Q:On("PET_JOURNAL_LIST_UPDATE", function()
  Q.Throttle("petlist", 1, function()
    local n = readJournal().n
    if n == had then return end
    local first = (had or 0) == 0
    had = n
    forget()
    -- (what was there all along is nothing new for your collection)
    if first and Q.Collectibles then Q.Collectibles.Again() end
    if Q.Planner and Q.Planner.steps then Q.Planner:Replan(1) end
  end)
end)

-- in the bags or the bank, worn, a toy you learned or a companion you have
function S.Owned(it)
  if itemCount(it) > 0 then return true end
  if IsEquippedItem and IsEquippedItem(it) then return true end
  if PlayerHasToy then
    local ok, has = pcall(PlayerHasToy, it)
    if ok and has then return true end
  end
  local PJ = C_PetJournal
  if PJ and PJ.GetPetInfoByItemID and PJ.GetNumCollectedInfo then
    -- (speciesID is the 13th value: name, icon, petType, creatureID, source, description, isWild, canBattle,
    -- tradable, unique, obtainable, displayID, speciesID - one _ short read the display id)
    local ok, _, _, _, _, _, _, _, _, _, _, _, _, species = pcall(PJ.GetPetInfoByItemID, it)
    if ok and species then
      local ok2, n = pcall(PJ.GetNumCollectedInfo, species)
      if ok2 and n and n > 0 then return true end
    end
  end
  if S.Learned(it) then return true end
  -- a companion / mount item teaches a spell: known = owned
  local spell = C_Item and C_Item.GetItemSpell and select(2, pcall(C_Item.GetItemSpell, it))
  local sid = spell and select(3, pcall(C_Item.GetItemSpell, it))
  if type(sid) == "number" then
    if (IsSpellKnown and IsSpellKnown(sid)) or (IsPlayerSpell and IsPlayerSpell(sid)) then return true end
  end
  return Q.char and Q.char.secretGot and Q.char.secretGot[it] == true or false
end

local function done(st, q)
  local QS = Q.Quests
  return (st and st.done and st.done[q]) or (QS and QS.done and QS.done[q]) or false
end
-- the torch: owned, or its quest done (also in the planned route)
function S.HasTorch(st)
  if done(st, 98372) or done(st, 99267) then return true end
  return S.Owned(TORCH)
end

-- what a secret's quest needs before it can be routed
function S.Gate(id, st)
  local ch = S.CHAINS[S.QUESTS[id] or ""]
  if not ch then return true end
  -- one version per character: not when another one is taken or done
  for _, group in ipairs(S.SAME) do
    for _, q in ipairs(group) do
      if q == id then
        for _, other in ipairs(group) do
          if other ~= id and (done(st, other) or (st and st.log and st.log[other]) or (Q.Quests.log and Q.Quests.log[other])) then return false end
        end
      end
    end
  end
  if ch.needs == "torch" and not S.HasTorch(st) then return false end
  if not (st and st.log and st.log[id]) and not (Q.Quests.log and Q.Quests.log[id]) then
    -- (the companion it is for: you have it already)
    if ch.got and S.Owned(ch.got) then return false end
    -- (the feed first: he stands next to the chickens)
    if id == 3861 and itemCount(FEED) == 0 and not Q.char.xmode and (Q.player.level or 1) >= 10 and (S.Wanted() or Q.char.forced and Q.char.forced[3861]) then return false end
  end
  return true
end

-- ------------------------------------------------------------------ fill in the database
local ALCAZ = 16620           -- Alcaz Prison (area id)
-- tips shown with these NPCs / objects (English; the language packs translate them)
S.NOTES = {
  -- Alcaz
  c264770 = "Mason Connery is chained up near the end of Alcaz Prison. Leave The Questioner (at the entrance) alive until you have his quest.",
  c256236 = "The Questioner: kill him only after taking Mason Connery's quest - he drops the Ornate Shackle Key.",
  o611086 = "Connery's Trunk: Moonbrook inn, upstairs (Westfall 43.4, 67.8) - click the loose floorboards by the chest.",
  -- Cozy Sleeping Bag
  o415107 = "Secret (Cozy Sleeping Bag): the burned-out remains by the debris pile at Alexston's Farmstead.",
  o424010 = "Secret (Cozy Sleeping Bag): the burned-out remains by the debris pile at Alexston's Farmstead.",
  o415106 = "Secret (Cozy Sleeping Bag): the rubble of the destroyed tower south of Camp Taurajo.",
  o417072 = "Secret (Cozy Sleeping Bag): the rubble of the destroyed tower south of Camp Taurajo.",
  o424005 = "Secret (Cozy Sleeping Bag): an abandoned camp up the mountain path northeast of Sun Rock Retreat. Stepping Stones' reward lights its campfire.",
  o424012 = "Secret (Cozy Sleeping Bag): the dirt mound at the top of the path north of the camp. Take the jumps slowly - a fall means climbing again.",
  o424007 = "Secret (Cozy Sleeping Bag): at Stonewrought Dam, jump down from the easternmost dwarf head. Miss it and you land in the Wetlands.",
  o406918 = "Secret (Cozy Sleeping Bag): the bag hanging on the wall inside Thoradin's Wall. From the Hillsbrad side, climb the debris of the broken cart into the wall.",
  o424006 = "Secret (Cozy Sleeping Bag): the scroll just below the bag - it hands you the Cozy Sleeping Bag.",
  -- Night Watchman's Torch / Dawn Waker
  c271866 = "Secret (Night Watchman's Torch): the dead Night Watch Guard lies at one of several spots in Duskwood and moves around - look after dark on the game clock. Accept An Unfortunate End on the body and hand it in right there.",
  o676059 = "Secret (Dawn Waker): use the Night Watchman's Torch here to reveal the Ancient Hilt. Altairus guards it: pull him away, run until he gives up, then come back - no need to kill him.",
  c259012 = "Secret (Dawn Waker): Ealaane wants the Ancient Skyborne Blade, small and glowing blue, at one of 48.9 72.7 / 50.4 44.3 / 66.3 43.2 / 59.9 82.2 on Zephras Isle.",
  o676051 = "Secret (Dawn Waker): the Ancient Heirloom ring - wear it (not just carry it) for the rest of the Dawn Waker secret.",
  c3616 = "Secret (Dawn Waker): after handing in the Clouded Water Globe, talk to Onu again and pick the extra dialog option for the Befouled Water Globe.",
  c12736 = "Secret (Dawn Waker): after handing in Baron Aquanis' globe, talk to Je'neu again and pick the extra dialog option for the Befouled Water Globe.",
  -- companions
  c269452 = "Secret (Excitable Slime): the slimes swim in the Undercity canals. Stand somewhere dry next to one, target it and /dance until it wriggles in place facing you - then it offers WRIGGLE. Buy Nutritious Slime Sludge from Boyle (by the Apothecarium) first.",
  c4612 = "Boyle sells the Nutritious Slime Sludge for WRIGGLE. (the Excitable Slime companion).",
  c620 = "Secret (Prairie Chicken): target a chicken and /chicken at it until it offers CLUCK! - bring Special Chicken Feed from Farmer Saldean.",
  c233 = "Farmer Saldean sells the Special Chicken Feed for CLUCK! (the Prairie Chicken companion).",
  c6548 = "Magus Tirth: /chicken at him to turn him back into a human, then /beckon - only then does he sell the Ancona Chicken.",
}

-- fill in what ForeverDB doesn't have (called by Data.lua right after loading it)
function Q.SecretsPatch(DB)
  local function setIfMissing(tbl, key, val)
    if not DB[tbl] then DB[tbl] = {} end
    if DB[tbl][key] == nil then DB[tbl][key] = val end
  end
  -- The Man in the Iron Chains: Mason Connery, a prisoner near the end of Alcaz Prison, gives it and
  -- takes it back; the Ornate Shackle Key drops from The Questioner (the boss at the entrance)
  setIfMissing("qg", 96335, { "c264770" })
  setIfMissing("qe", 96335, { "c264770" })
  setIfMissing("drop", 274029, { 256236, 10000 })
  -- More Valuable Than Gold: freed Mason gives it; Connery's Trunk in the Moonbrook inn takes it
  setIfMissing("qg", 96337, { "c264845" })
  setIfMissing("qe", 96337, { "o611086" })
  -- State Secrets needs the Document Box from More Valuable Than Gold, and only one version is done
  local same = { 96376, 96377, 96379 }
  for _, q in ipairs(same) do
    local x = DB.qx and DB.qx[q]
    if x then
      if x[3] == nil then x[3] = { 96337 } end
      if x[5] == nil then
        local others = {}
        for _, o in ipairs(same) do if o ~= q then others[#others + 1] = o end end
        x[5] = others
      end
    end
  end
  -- the torch: one version per character
  for _, pair in ipairs({ { 98372, 99267 }, { 99267, 98372 } }) do
    local x = DB.qx and DB.qx[pair[1]]
    if x and x[5] == nil then x[5] = { pair[2] } end
  end
  -- Alcaz Prison's entrance (the portal in the tower's basement, Dustwallow Marsh 75.3, 14.1)
  if not (DB.dng and DB.dng[ALCAZ]) and Q.Data and Q.Data.EXTRA_DNG and not Q.Data.EXTRA_DNG[ALCAZ] then
    Q.Data.EXTRA_DNG[ALCAZ] = { "Alcaz Prison", 15, { 1445, 753, 141 } }
  end
  -- the people inside Alcaz Prison: the route takes you to its entrance
  for _, k in ipairs({ "c264770", "c264845", "c256236" }) do setIfMissing("ind", k, { ALCAZ }) end
  -- Connery's Trunk: Moonbrook inn, second floor (Westfall 43.4, 67.8)
  setIfMissing("spm", "o611086", { [1436] = { 434, 678 } })
  -- the Ancient Heirloom (replacement / for everyone who isn't Skyborne): top floor of the tower
  setIfMissing("spm", "o676051", { [2521] = { 417, 234 } })
  DB.note = DB.note or {}
  for k, v in pairs(S.NOTES) do if DB.note[k] == nil then DB.note[k] = v end end
end

-- one version done: the others are done too
Q:On("QUEST_TURNED_IN", function(id)
  for _, group in ipairs(S.SAME) do
    for _, q in ipairs(group) do
      if q == id and Q.Quests then
        for _, other in ipairs(group) do Q.Quests.done[other] = true end
      end
    end
  end
end)
Q:On("QC_READY", function()
  local QS = Q.Quests
  if not (QS and QS.done) then return end
  for _, group in ipairs(S.SAME) do
    local any = false
    for _, q in ipairs(group) do if QS.done[q] then any = true end end
    if any then for _, q in ipairs(group) do QS.done[q] = true end end
  end
end)

-- ------------------------------------------------------------------ secrets mode
-- The guide's Secrets button (or /qc secrets): a window listing every secret - pick one, or "All secrets", and
-- the route becomes only that: its quests at any level you can take them (with the chains that unlock them)
-- and its steps that aren't quests (route tasks), one secret's steps in their order. Q.char.xmode = "all" | a
-- secret's key. Dungeon / event mode and secrets mode end each other.
local function me()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  local c = UnitClass and select(2, UnitClass("player"))
  return f, c
end
local CLASS_NAME = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
  SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
local function className(c)
  local g = LOCALIZED_CLASS_NAMES_MALE
  return (type(g) == "table" and g[c]) or L[CLASS_NAME[c] or c]
end
local function lvl() return (Q.player and Q.player.level) or (UnitLevel and UnitLevel("player")) or 1 end
local function QS() return Q.Quests end
local function qDone(q) local qs = QS(); return qs and qs.done and qs.done[q] or false end
local function qLog(q) local qs = QS(); return qs and qs.log and qs.log[q] ~= nil or false end
-- (owned, cached for a second: a build asks it for every step of every secret)
local ownedAt, ownedC = 0, {}
local function have(it)
  if not it then return false end
  local t = GetTime and GetTime() or 0
  if t - ownedAt > 1 then ownedAt = t; wipe(ownedC) end
  local v = ownedC[it]
  if v == nil then v = itemCount(it) > 0 or S.Owned(it); ownedC[it] = v end
  return v
end
local function marks() Q.char.secretStep = Q.char.secretStep or {}; return Q.char.secretStep end
-- a step's mark key: what the step is about, not where it sits in the list (the list may grow)
local function markKey(e, i)
  local s = e.steps[i]
  return e.key .. ":" .. s.t .. ":" .. tostring(s.q or s.item or s.npc or s.obj or i)
end
-- ForeverDB doesn't know who gives / takes the quest yet (the collector learns it when you do it): the route
-- goes to the step's own NPC / spot instead of dropping it (ForeverDB R-1)
local function noGiver(q)
  local D = Q.Data
  return D and D.Givers and #(D:Givers(q) or {}) == 0 and not (D.startItem and D.startItem[q]) or false
end
local function noEnder(q)
  local D = Q.Data
  return D and D.Enders and #(D:Enders(q) or {}) == 0 or false
end
S.NoGiver, S.NoEnder = noGiver, noEnder
-- an item an NPC / object hands over in a conversation (ForeverDB.gift, recorded by the collector)
local function giftOf(s)
  local g = ForeverDB and ForeverDB.gift
  local k = s.npc and ("c" .. s.npc) or (s.obj and ("o" .. s.obj))
  local list = g and k and g[k]
  return type(list) == "table" and list or nil
end
-- a step for this character: its faction, and a quest your race / class / faction can take (a quest ForeverDB has
-- no giver for yet still counts: QS:Info can't know it's yours)
local function forMe(s)
  local fac = me()
  if s.f and fac and s.f ~= fac then return false end
  if s.q and not qDone(s.q) and not qLog(s.q) and QS() and not QS():Info(s.q) then
    if not noGiver(s.q) then return false end
    -- (no giver known: still the quest's own race / class limits)
    local D, qs, p = Q.Data, QS(), Q.player
    local x = D and D.QuestExtra and D:QuestExtra(s.q) or {}
    local races = (qs.RACE_FIX and qs.RACE_FIX[s.q]) or x[1]
    if p and races and races ~= 0 and qs.RaceOK and not qs.RaceOK(races, p.race, p.faction) then return false end
    if p and x[2] and x[2] ~= 0 and not Q.HasBit(x[2], p.classID) then return false end
  end
  return true
end
-- every quest of the secret for this character (also the ones no step names: they come in their own order)
-- (yours: by race, class and side - not whether your route settings show it now: QS:Info leaves those out, and a secret with an
-- open quest looked done)
local function yours(q)
  local D, qs, p = Q.Data, QS(), Q.player
  if not (D and qs and p) then return false end
  if qs:Info(q) then return true end
  if not D:Quest(q) then return false end
  local x = D:QuestExtra(q) or {}
  local races = (qs.RACE_FIX and qs.RACE_FIX[q]) or x[1]
  if races and races ~= 0 and qs.RaceOK and not qs.RaceOK(races, p.race, p.faction) then return false end
  if x[2] and x[2] ~= 0 and not Q.HasBit(x[2], p.classID) then return false end
  if x[14] and qs.HasSkill and not qs.HasSkill(x[14]) then return false end
  local foe, any, ok = p.faction == "A" and "H" or "A", false, false
  for _, k in ipairs(D:Givers(q) or {}) do
    any = true
    if tostring(k):sub(1, 1) ~= "c" or D:Faction(tonumber(tostring(k):sub(2))) ~= foe then ok = true end
  end
  return ok or not any and D.startItem and D.startItem[q] ~= nil
end
local function questsOf(e)
  local out = {}
  for _, q in ipairs(e.quests or {}) do if qDone(q) or qLog(q) or yours(q) then out[#out + 1] = q end end
  return out
end
-- the secret is finished: you have what it gives, you said so, or every quest of it for you is done
function S.EntryDone(e)
  if Q.char.secretDone and Q.char.secretDone[e.key] then return true end
  if e.got and have(e.got) then return true end
  if e.key == "books" then local B = Q.Books; return B and B.Left and B.Left() == 0 or false end
  local qs = questsOf(e)
  if #qs == 0 then return false end
  -- (versions of one quest: one done counts for all - S.SAME)
  for _, q in ipairs(qs) do if not qDone(q) then return false end end
  return true
end
-- what shows a step is done: its quest done (a step that leads to a quest: that quest in your log - its item
-- alone isn't enough, you still have to start the quest), its item seen in your bags / bank / collection (kept:
-- a figurine used up at the lantern still counts), your own "done" mark - or any later step done
local function evidence(e, i, s)
  local m = marks()
  local k = markKey(e, i)
  if m[k] then return true end
  if s.q then
    if qDone(s.q) then return true end
    -- (a step done while its quest is on - the bellows, the wardrobe: done once the quest is ready to hand in)
    if s.during then
      local lq = QS() and QS().log and QS().log[s.q]
      return lq ~= nil and lq.complete == true
    end
    if s.t ~= "quest" and qLog(s.q) then return true end
    if s.t ~= "quest" then return false end
  end
  if s.item and s.t ~= "use" and have(s.item) then m[k] = true; return true end
  -- (a talk step that hands an item over: ForeverDB's gift table says which)
  if s.t == "talk" and not s.item then
    for _, g in ipairs(giftOf(s) or {}) do
      if have(g) then m[k] = true; return true end
    end
  end
  return false
end
function S.StepDone(e, i)
  if S.EntryDone(e) then return true end
  local steps = e.steps or {}
  for j = i, #steps do
    if forMe(steps[j]) and evidence(e, j, steps[j]) then return true end
  end
  return false
end
-- where a step is (a point the route can go to): its map spot, else the NPC / object's spawn on the step's map
-- nearest to you (a chicken in Westfall, not the first chicken in the database) - nil inside a dungeon
local spots = {}
function S.StepPoint(e, i)
  local key = e.key .. ":" .. i
  local p = spots[key]
  if p ~= nil then return p or nil end
  local s = e.steps[i]
  local D = Q.Data
  -- (ForeverDB's spot first - the NPC / object where the database has it; the guide's own waypoint is the
  -- fallback, "not confirmed yet" - ForeverDB R-1)
  local nearest = false
  if D and D.Points then
    local P = Q.Planner
    local best = P.NearestOf({ s.npc and ("c" .. s.npc) or "o" .. (s.obj or 0), s.npc and s.obj and ("o" .. s.obj) or nil }, function(pt) return not s.m or not P.MapOf or P.MapOf(pt) == s.m end)
    if best then p = { i = best.i, x = best.x, y = best.y, dungeon = best.dungeon }; nearest = true end
  end
  if not p and D and s.m and s.x and s.y and D.WorldPos then
    local wi, wx, wy = D:WorldPos(s.m, s.x / 100, s.y / 100)
    if wi then p = { i = wi, x = wx, y = wy, m = s.m, mx = s.x / 100, my = s.y / 100, unconfirmed = true } end
  end
  -- (none on the step's map and no waypoint of the guide's own: where the database has it anywhere)
  if not p and D and D.Points and s.m then
    local best = Q.Planner.NearestOf({ s.npc and ("c" .. s.npc) or "o" .. (s.obj or 0), s.npc and s.obj and ("o" .. s.obj) or nil })
    if best then p = { i = best.i, x = best.x, y = best.y, dungeon = best.dungeon }; nearest = true end
  end
  -- (a spot that depends on where you are isn't kept)
  if not nearest then spots[key] = p or false end
  return p
end
-- ------------------------------------------------------------------ levels
-- the level a place asks for (user 2026-12-13: "the scarlet banner requires entry to scarlet monestary which
-- clearly my level 10 paladin can't"): inside a dungeon its Group Finder level (the lowest wing's; a raid 60),
-- else the lowest level of the zone it's in (towns and cities ask for none)
local dunLow, dunByName, ranges
local function dungeonLevel(area)
  if not dunLow then
    local DG = Q.Dungeons
    local ok, list = pcall(function() return DG and DG.List and DG:List() end)
    local t, n = {}, {}
    for _, d in ipairs(ok and type(list) == "table" and list or {}) do
      if d.area and d.lo and (not t[d.area] or d.lo < t[d.area]) then t[d.area] = d.lo end
      if d.name and d.lo and (not n[d.name] or d.lo < n[d.name]) then n[d.name] = d.lo end
    end
    if next(t) then dunLow, dunByName = t, n end   -- (read again until the dungeon list is there)
  end
  local lo = dunLow and dunLow[area]
  if lo then return lo end
  local D = Q.Data
  -- (the list keeps one area id per dungeon name: the same dungeon under another id goes by its name)
  local dd = dunByName and D and D.Dungeon and D:Dungeon(area)
  lo = dd and dd[1] and dunByName[dd[1]]
  if lo then return lo end
  if D and D.RAID_AREA and D.RAID_AREA[area] then return 60 end
  return nil
end
local function placeLevel(pt)
  if not pt then return 0 end
  if pt.dungeon then return dungeonLevel(pt.dungeon) or 0 end
  local P, Z = Q.Planner, Q.Zones
  if not ranges and Z and Z.Ranges then
    local r = Z.Ranges()
    if next(r) then ranges = r end
  end
  local map = pt.m or (P and P.MapOf and P.MapOf(pt))
  local r = map and ranges and ranges[map]
  return r and r[1] or 0
end
-- a quest you don't have yet: its own level requirement, and the level of where you pick it up
local function questLevel(q)
  local inf = QS():Info(q)
  local need = (inf and inf.min) or 0
  if qLog(q) then return need end
  local D = Q.Data
  local best
  for _, k in ipairs((D and D.Givers and D:Givers(q)) or {}) do
    for _, pt in ipairs((D.Points and D:Points(k)) or {}) do
      local l = placeLevel(pt)
      if not best or l < best then best = l end
    end
  end
  return math.max(need, best or 0)
end
S.QuestLevel = questLevel
-- the level a step asks for: where it is (a quest step: the quest's own)
function S.StepLevel(e, i)
  local s = e.steps[i]
  if not s then return 0 end
  if s.t == "quest" and s.q then return questLevel(s.q) end
  return placeLevel(S.StepPoint(e, i))
end

-- a secret's state for the route: the quests to do now, and the first step that isn't a quest (the route task).
-- A step waits for the quests before it to be at least picked up (the key only drops with the quest); steps
-- past `upto` are guide lines only.
function S.Next(e)
  local quests, task, ti, kind = {}, nil, nil, nil
  if S.EntryDone(e) then return quests end
  local seen = {}
  -- (a step your level isn't ready for - a dungeon, a zone above you, a quest you can't take yet - and the
  -- steps after it wait: `wait` = the level it asks for)
  local wait
  local mylv = lvl()
  local function low(n) if n and n > mylv then wait = n; return true end return false end
  local function addQ(q)
    if q and not seen[q] and not qDone(q) then
      if low(questLevel(q)) then return false end
      seen[q] = true; quests[#quests + 1] = q
    end
    return true
  end
  local waiting = false                -- an earlier quest step isn't picked up yet
  -- the quest's own earlier quests aren't done (it can't be had yet): the route does those first
  local function chainOpen(q)
    local P = Q.Planner
    if not (P and P.NeedChain) or qLog(q) then return false end
    for c in pairs(P.NeedChain(q)) do if c ~= q and not qDone(c) then return true end end
    return false
  end
  for i, s in ipairs(e.steps or {}) do
    if e.upto and i > e.upto then break end
    if forMe(s) then
      local pt = s.t ~= "quest" and s.t ~= "note" and S.StepPoint(e, i)
      -- (ForeverDB knows no giver for the quest yet, or no one to hand it in to: go to the step's own NPC / spot -
      -- the collector learns the real one when you do it)
      local lq = s.t == "quest" and s.q and not qDone(s.q)
      local need = lq and ((not qLog(s.q) and noGiver(s.q) and not chainOpen(s.q) and not S.StepDone(e, i)
          and not (s.item and have(s.item)) and "giver")
        or (qLog(s.q) and noEnder(s.q) and QS().log[s.q].complete and "ender")) or nil
      -- (hand-in: the LAST quest step naming the quest - the first is usually the one who gives it; done only
      -- by its own "Done" mark - a later step of the quest is done as soon as the quest is in your log)
      local at = i
      if need == "ender" then
        for j = #e.steps, i, -1 do
          local sj = e.steps[j]
          if sj.q == s.q and sj.t == "quest" and forMe(sj) and not (e.upto and j > e.upto) and S.StepPoint(e, j) then
            at = j; break
          end
        end
        if marks()[markKey(e, at)] then need = nil end
      end
      local qpt = need and S.StepPoint(e, at)
      if need and qpt and not waiting then
        if low(math.max(placeLevel(qpt), need == "giver" and questLevel(s.q) or 0)) then break end
        task, ti, kind = e.steps[at], at, need
        break
      elseif s.t == "quest" and s.q then
        if not addQ(s.q) then break end
        if not qDone(s.q) and not qLog(s.q) then waiting = true end
      elseif s.during and s.q then
        -- (done while its quest is on: the quest first, then this step - shown until the quest is ready)
        if not addQ(s.q) then break end
        if not qLog(s.q) then waiting = true
        elseif not S.StepDone(e, i) and pt and not waiting then
          if low(placeLevel(pt)) then break end
          task, ti = s, i; break
        end
      elseif s.q and not qDone(s.q) and (qLog(s.q) or not pt or chainOpen(s.q)
          or (s.item and (s.t == "kill" or s.t == "loot") and have(s.item))) then
        -- (a step that leads to a quest: the quest is in your log, the step has no place on the map, the
        -- quest's earlier quests come first, or you have the item it starts from: the route takes the quest)
        if not addQ(s.q) then break end
        if chainOpen(s.q) then waiting = true end
      elseif not S.StepDone(e, i) and pt and not waiting then
        if low(placeLevel(pt)) then break end
        task, ti = s, i
        break
      elseif not S.StepDone(e, i) and pt then
        break                          -- (do the quests above first; this step comes next)
      end
      -- (a note, or a step with no place on the world map: a guide line - it doesn't hold the rest up)
    end
  end
  -- quests of the secret no step names (On the Lam, the other faction's State Secrets): the planner takes them
  -- in their own order (each needs the one before it)
  if not e.upto then
    local named = {}
    for _, s in ipairs(e.steps or {}) do if s.q then named[s.q] = true end end
    if not wait then
      for _, q in ipairs(e.quests or {}) do if not named[q] and S.Gate(q) then if not addQ(q) then break end end end
    end
  end
  return quests, task, ti, kind, wait
end
-- which secrets the mode routes: "all" = every one marked routable for you, else the one you picked
local function picked(key, e)
  if key == "all" then return e.route == "yes" and e.solved ~= false end
  return e.key == key and e.route ~= "notes"
end
-- can you do it, and if not why (a short line for the window)
function S.Can(e)
  local fac, cls = me()
  -- (unsolved: shown; one with known steps can be picked alone - the known steps only)
  if e.solved == false and e.route == "notes" then return false, L["Not solved yet"] end
  if e.faction and fac and e.faction ~= fac then return false, L(e.faction == "Alliance" and "Alliance only" or "Horde only") end
  if e.class and cls then
    local ok = false
    for _, c in ipairs(e.class) do if c == cls then ok = true end end
    if not ok then
      local names = {}
      for _, c in ipairs(e.class) do names[#names + 1] = className(c) end
      return false, L("%s only", table.concat(names, " / "))
    end
  end
  if S.EntryDone(e) then return false, L["Done"] end
  if e.route == "notes" then return false, L["Guide only - see the steps"] end
  local mine = false
  for _, s in ipairs(e.steps or {}) do if forMe(s) then mine = true end end
  if not mine then return false, L["Not for your character"] end
  if (e.minLevel or 1) > lvl() then return false, L("From level %d", e.minLevel) end
  -- (where the next step is - a dungeon, a zone above you - or the next quest asks for more than your level)
  if e.key ~= "books" then
    local qs, task, _, _, wait = S.Next(e)
    if wait and #qs == 0 and not task then return false, L("From level %d", wait) end
  end
  if e.solved == false then return true, L["Not solved yet - the known steps only"] end
  return true
end
-- how it stands for you, for the colour of its box (user 2026-12-23: "Done should be in green boxes, unable to do in red, available stay
-- the same"): "done", "no" (not for you, not yet, not solved), "guide" (yours to do, only not by a route), "open"; and why
function S.State(e)
  if S.EntryDone(e) then return "done", L["Done"] end
  local ok, why = S.Can(e)
  if ok then return "open", why end
  if e.route == "notes" and why == L["Guide only - see the steps"] then
    if (e.minLevel or 1) > lvl() then return "no", L("From level %d", e.minLevel) end
    local mine = #(e.steps or {}) == 0
    for _, s in ipairs(e.steps or {}) do if forMe(s) then mine = true end end
    if not mine then return "no", L["Not for your character"] end
    return "guide", why
  end
  return "no", why
end
-- the quests secrets mode routes: every secret you can do (or the one you picked) and the chains to them
-- (the library books: Books.lua's own steps - pick up, bank, hand in, rewards)
function S.Targets(key)
  local set = {}
  local P = Q.Planner
  for _, e in ipairs(S.LIST) do
    if picked(key, e) and select(1, S.Can(e)) and e.key ~= "books" then
      local qs = S.Next(e)
      for _, q in ipairs(qs) do
        if QS():Info(q) and S.Gate(q) then
          set[q] = true
          if P and P.NeedChain and not qLog(q) then
            for c in pairs(P.NeedChain(q)) do if not qDone(c) and QS():Info(c) then set[c] = true end end
          end
        end
      end
    end
  end
  return set
end
-- a step that isn't a quest still to do (so a secret of only such steps keeps the mode on)
function S.TasksLeft(key)
  for _, e in ipairs(S.LIST) do
    if picked(key, e) and select(1, S.Can(e)) then
      local _, task = S.Next(e)
      if task then return true end
      if e.key == "books" and Q.Books and Q.Books.Left and (Q.Books.Left() or 0) > 0 then return true end
    end
  end
  return false
end
-- the mode ran out: every picked secret done, or only steps left the route can't lead to (in a dungeon, a group)
function S.AllDone(key)
  for _, e in ipairs(S.LIST) do
    if picked(key, e) and not S.EntryDone(e) and select(1, S.Can(e)) then return false end
  end
  return true
end
function S.Entry(key) for _, e in ipairs(S.LIST) do if e.key == key then return e end end end
-- the picture for a secret whose item that marks it done (got) has no icon the game or ForeverDB knows (or no such
-- item): an item of its reward (or, per faction, the one yours gets), else a look-alike item or a plain icon; a bare
-- name is one of Questicus's own textures (Media)
S.ICONS = {
  demonhidesack = 10959, thawpelt = 9587, explorersknapsack = 11324, spidersilk = 276891, deviatehides = 918,
  vyrin = 270017, nightwatch = 1729, ooze = 3352, sander = 3343,
  signpost = { Alliance = 270868, Horde = 270870 }, chicken = 11110, tashkal = 276909, mystmane = 285228,
  viper = 6473, kroldok = 275005, kalimdor = 285330, silverwaves = 278051, whisperinghorror = 268812,
  highway = 277208, faithful = 257332, rogue = 219343, shamanweapons = 280607, partners = 284715,
  blackmaw = 273050, galloping = 271871, zendraas = 255658, books = { Alliance = 277648, Horde = 277649 },
  stonekey = 281358, studywell = 280740, hiddenblade = "Interface\\Icons\\INV_Sword_04", baelmodan = "i_portal",
  taldramir = "Interface\\Icons\\Spell_Nature_ProtectionformNature", wisp = "Interface\\Icons\\Spell_Nature_WispSplode",
  karazhansmiley = "Interface\\Icons\\INV_Misc_Spyglass_02",
  veterans = "Interface\\Icons\\Spell_Holy_SenseUndead", hyjalchicken = 11110,   -- (SecretsExtra.lua)
  strahnbrad = 273654, divinestorm = 9397, lordaeron = 271218,
}
S.NOICON = "Interface\\Icons\\INV_Misc_QuestionMark"
function S.ItemIcon(it)
  if type(it) ~= "number" then return nil end
  local tex = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it)
  if tex and tex ~= 0 and tex ~= 134400 then return tex end   -- 134400: the game's own question mark (no data yet)
  local db = Q.Data and Q.Data.db
  local r = db and db.item and db.item[it]
  return r and r[8] and r[8] ~= 0 and r[8] or nil
end
function S.Icon(e)
  if not e then return S.NOICON end
  local tex = S.ItemIcon(e.got)
  if tex then return tex end
  local v = S.ICONS[e.key]
  if type(v) == "table" then
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    v = v[fac] or v.Alliance or v.Horde
  end
  if type(v) == "number" then return S.ItemIcon(v) or S.NOICON end
  if type(v) == "string" then return (v:find("\\", 1, true) and v) or (Q.MEDIA .. v) end
  return e.icon or S.NOICON
end
-- the one secret you picked waits for your level (its next step is somewhere above it): that level, else nil
function S.WaitLevel(key)
  local e = key ~= "all" and S.Entry(key)
  if not e or e.key == "books" or S.EntryDone(e) then return nil end
  local _, task, _, _, wait = S.Next(e)
  if wait and not task then return wait end
  return nil
end
-- a skipped route task (P.later key) that belongs to the secrets mode that's on now
function S.ModeOwns(k)
  local xm = Q.char.xmode
  if not xm or type(k) ~= "string" then return false end
  if k:find("^taskbook") then return xm == "all" or xm == "books" end
  local key = k:match("^tasksecret:([^:]+):%d+$")
  local e = key and S.Entry(key)
  return e ~= nil and picked(xm, e) and select(1, S.Can(e)) == true
end
function S.ModeName(key)
  if key == "all" then return L["All secrets"] end
  local e = S.Entry(key)
  return e and L[e.name] or key
end
function S.Mode(key)
  Q.char.xmode = key
  if key then Q.char.dmode, Q.char.dwing, Q.char.emode, Q.char.gmode, Q.char.farm = nil, nil, nil, nil, nil end
  local P = Q.Planner
  if key then Q:Print(L("secrets mode: %s - the route only does that now (the Secrets button again to leave)", S.ModeName(key)))
  else Q:Print(L["secrets mode off - back to the normal route"]) end
  if P and P.ModeChanged then P:ModeChanged() end
  Q:Send("QC_XMODE_CHANGED", key)
  if S.Refresh then S.Refresh() end
end
-- the step menu's "Done - next step" on a secret's step (the game can't tell: an emote, a tame, a talk)
function S.MarkStep(task)
  -- (something you only buy: without it there is nothing to note down, the step just waits until your next login)
  if task and task.use then
    if Q.Planner then Q.Planner.later["task" .. task.key] = true; Q.Planner:Replan(0.2) end
    return
  end
  -- (Completionist's old secret tasks: the thing they get you)
  if task and not task.entry and task.item and not task.use then
    Q.char.secretGot = Q.char.secretGot or {}
    Q.char.secretGot[task.item] = true
    if Q.Planner then Q.Planner:Replan(0.2) end
    return
  end
  local e = task and task.entry and S.Entry(task.entry)
  if not (e and task.idx and e.steps[task.idx]) then return end
  marks()[markKey(e, task.idx)] = true
  if Q.Planner then Q.Planner:Replan(0.2) end
  if S.Refresh then S.Refresh() end
end
-- the window's right-click: done / not done for a secret the game can't check (a tamed pet, a boss killed);
-- "not done" also forgets its steps' marks
function S.MarkDone(key, on)
  Q.char.secretDone = Q.char.secretDone or {}
  Q.char.secretDone[key] = on and true or nil
  if not on then
    local m = marks()
    for k in pairs(m) do if k:sub(1, #key + 1) == key .. ":" then m[k] = nil end end
  end
  if Q.Planner then Q.Planner:Replan(0.2) end
  if S.Refresh then S.Refresh() end
end

-- ------------------------------------------------------------------ route tasks (the steps that aren't quests)
local ICON = { loot = "loot", use = "use", emote = "use", talk = "talk", buy = "buy", kill = "kill", tame = "kill" }
local tasks = {}
-- the ForeverDB collector is on (it learns what this step shows it)
local function collecting()
  local C = DBCollector
  if not (C and C.Enabled) then return false end
  local ok, on = pcall(C.Enabled, C)
  return ok and on == true
end
local function taskOf(e, i, s, kind, pt)
  local key = "secret:" .. e.key .. ":" .. i
  local t = tasks[key]
  if not t then
    t = { key = key, secret = true, entry = e.key, idx = i, item = s.item, icon = ICON[s.t] or "use", quests = {} }
    tasks[key] = t
  end
  local extra = ""
  if kind == "giver" then extra = " |cffc0c0c0(" .. L["take the quest here - not confirmed yet"] .. ")|r"
  elseif kind == "ender" then extra = " |cffc0c0c0(" .. L["hand the quest in here - not confirmed yet"] .. ")|r"
  elseif pt and pt.unconfirmed then extra = " |cffc0c0c0(" .. L["not confirmed yet"] .. ")|r" end
  t.icon = (kind == "giver" and "talk") or (kind == "ender" and "talk") or ICON[s.t] or "use"
  t.text = "|cffffd100" .. L[e.name] .. ":|r " .. L[s.text] .. extra
  t.short = L[e.name]
  t.why = { L["Secret"] .. ": " .. L[e.name] .. " - " .. L[e.reward] }
  if collecting() then
    if kind then
      t.why[2] = L["ForeverDB doesn't know who gives / takes this quest yet - doing it teaches it (ForeverDB collector on)"]
    elseif pt and pt.unconfirmed and (s.npc or s.obj) then
      t.why[2] = L["ForeverDB doesn't know this spot yet - doing this step teaches it (ForeverDB collector on)"]
    end
  end
  return t
end
-- Completionist (no secrets mode): its two old secret tasks, unchanged - the Ancient Heirloom (once you have
-- the torch) and the singing frog
local OLD = {
  { key = "heirloom", item = 264908, map = 2521, x = 0.417, y = 0.234, work = 25, icon = "loot",
    text = "Secret: pick up the Ancient Heirloom (Zephras Isle, top floor of the tower) and wear it",
    why = "Dawn Waker secret: the ring has to be worn for the Highborne spirit, the switches and the vault to show up later",
    gate = function(st) return S.HasTorch(st) and not ((st and st.done and st.done[92460]) or qDone(92460)) end },
  { key = "gustjumper", item = 268109, map = 2521, x = 0.51, y = 0.72, work = 40, icon = "use",
    text = "Secret: /sing by the frogs (Zephras Isle) - a Musical Gustjumper joins you",
    why = "Hidden companion: use /sing next to the group of frogs; another frog appears and becomes your pet" },
  -- (user 2026-12-27: "The secret quest cluck has to be done in westfall where the feed is sold")
  { key = "chickenfeed", item = FEED, quest = 3861, use = true, npc = 233, work = 15, icon = "buy",
    text = "Special Chicken Feed from Farmer Saldean, Westfall",
    why = "Farmer Saldean sells the Special Chicken Feed for CLUCK! (the Prairie Chicken companion).",
    gate = function(st) return me() == "Alliance" and lvl() >= 10 and not done(st, 3861) and not qLog(3861) and not (st and st.log and st.log[3861]) and not S.Owned(11110)
      and not (Q.char.skipped and Q.char.skipped[3861]) and not (Q.char.blocked and Q.char.blocked[3861]) and not Q.Planner.OptedOut(3861) end },
}
S.TASKS = OLD
local oldPts, oldTasks = {}, {}
local fed                                -- was the feed in your bags when the route was worked out?
local function oldPoint(t)
  local p = oldPts[t.key]
  if p == nil then
    local D = Q.Data
    local i, x, y
    if D and t.npc then local pt = D:Points("c" .. t.npc)[1]; if pt then i, x, y = pt.i, pt.x, pt.y end
    elseif D then i, x, y = D:WorldPos(t.map, t.x, t.y) end
    p = i and x and { i = i, x = x, y = y, m = t.map, mx = t.x, my = t.y } or false
    oldPts[t.key] = p
  end
  return p or nil
end
Q:On("QC_READY", function()
  local P = Q.Planner
  if S.registered or not (P and P.AddTasks) then return end
  S.registered = true
  P.AddTasks(function(st, lv, add, travel)
    local QS = Q.Quests
    -- (following a party leader: no secrets mode - the leader's route)
    local xm = Q.char.xmode
    if xm and P.Syncing and P.Syncing() then xm = nil end
    if not xm then
      local on = Q.WantExtra and Q.WantExtra("secrets")
      fed = itemCount(FEED) > 0
      for _, t in ipairs(OLD) do
        -- (without the secrets: only for a quest you put on the route yourself. use: something that is used up counts only while you carry it)
        local mine = on or t.quest and Q.char.forced and Q.char.forced[t.quest]
        local got = t.use and itemCount(t.item) > 0 or not t.use and S.Owned(t.item)
        if mine and not got and (not t.gate or t.gate(st)) then
          local pt = oldPoint(t)
          if pt and st.pos then
            local task = oldTasks[t.key]
            if not task then
              task = { key = "secret:" .. t.key, secret = true, item = t.item, use = t.use, icon = t.icon,
                text = "|cffffd100" .. L[t.text] .. "|r", short = L[t.text], why = { L[t.why] } }
              oldTasks[t.key] = task
            end
            add(task, pt, travel(st.pos, pt, lv) + (t.work or 20), QS.QuestXP(lv, lv) * 1.2)
          end
        end
      end
      return
    end
    for _, e in ipairs(S.LIST) do
      if picked(xm, e) and select(1, S.Can(e)) then
        local _, s, i, kind = S.Next(e)
        local pt = s and S.StepPoint(e, i)
        if pt and st.pos then
          add(taskOf(e, i, s, kind, pt), pt, travel(st.pos, pt, lv) + 40, QS.QuestXP(lv, lv) * 3)
        end
      end
    end
  end, "secret")
end)
-- learned a companion / toy right at a secret's step: that step is done (when the game can't say)
local function markNear()
  local P = Q.Planner
  local s = P and P.steps and P.steps[1]
  if not (s and s.type == "task" and s.task and s.task.secret) then return end
  local here = Q.Data and Q.Data:PlayerPos()
  if not (here and s.point and Q.Data.Dist(here, s.point) < 60) then return end
  if s.task.entry then S.MarkStep(s.task)
  elseif s.task.item and not s.task.use then
    Q.char.secretGot = Q.char.secretGot or {}
    Q.char.secretGot[s.task.item] = true
    P:Replan(0.5)
  end
end
Q:On("COMPANION_LEARNED", markNear)
Q:On("NEW_PET_ADDED", markNear)
Q:On("NEW_TOY_ADDED", function() if Q.Planner then Q.Planner:Replan(1) end end)
-- the thing a step gets you is there; the feed was bought, used, sold: worked out again
Q:On("BAG_UPDATE_DELAYED", function()
  local P = Q.Planner
  if not (P and P.steps and Q.char) then return end
  local n, s = itemCount(FEED) > 0, P.steps[1]
  if fed == nil then fed = n end
  local got = s and s.type == "task" and s.task and s.task.secret and not s.task.entry and not s.task.use and s.task.item and S.Owned(s.task.item)
  if n ~= fed or got then fed = n; P:Replan(0.5) end
end)
-- items arriving can finish a step: look again
Q:On("BAG_UPDATE_DELAYED", function() ownedAt = 0 end)
Q:On("BAG_UPDATE_DELAYED", function() if Q.char.xmode and Q.Planner then Q.Throttle("secretbags", 2, function() Q.Planner:Replan(0.5) end) end end)

-- ------------------------------------------------------------------ the window
S.GROUPS = {
  { "bags", "Free bags" }, { "collect", "Toys, pets and mounts" }, { "gear", "Gear and perks" },
  { "hidden", "Hidden bosses and places" }, { "class", "Class secrets" }, { "unsolved", "Unsolved - only the known steps can be routed" },
}
local win, rows = nil, {}
local function rowFrame(i)
  local T = Q.T
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, win.body)
  r:SetHeight(34)
  r.hl = T.Glow(r, 0.07)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(24, 24)
  r.icon:SetPoint("LEFT", 4, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(r.icon)
  r.name = T.Text(r, 12, T.c.text)
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
  r.name:SetPoint("RIGHT", -6, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r.sub = T.Text(r, 10, T.c.dim)
  r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
  r.sub:SetPoint("RIGHT", -6, 0)
  r.sub:SetJustifyH("LEFT")
  r.sub:SetWordWrap(false)
  r:SetScript("OnEnter", function(self)
    local e = self.e
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L[e.name], 1, 0.82, 0)
    if e.reward then GameTooltip:AddLine(L[e.reward], 1, 1, 1, true) end
    if e.desc then GameTooltip:AddLine(L[e.desc], 0.8, 0.8, 0.8, true) end
    if self.why then GameTooltip:AddLine(self.why, 1, 0.5, 0.5, true) end
    -- the steps (done ones ticked); a step for the other faction left out
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    local n = 0
    for i, s in ipairs(e.steps or {}) do
      if not (s.f and fac and s.f ~= fac) then
        n = n + 1
        local ok = S.StepDone(e, i)
        GameTooltip:AddLine((ok and "|cff7fdc5a+|r " or "|cffffd100" .. n .. ".|r ") .. L[s.text], ok and 0.55 or 0.85, ok and 0.55 or 0.85, ok and 0.55 or 0.85, true)
      end
    end
    GameTooltip:AddLine(self.tip, 0.6, 0.6, 0.6, true)
    if not e.got then GameTooltip:AddLine(L["Right-click: mark it done / not done (the game can't tell for this one)"], 0.6, 0.6, 0.6, true) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end
local heads = {}
local function head(i)
  local T = Q.T
  local h = heads[i]
  if not h then h = T.Text(win.body, 11, T.c.gold); heads[i] = h end
  return h
end
function S.Refresh()
  if Q.Hub then Q.Hub.Soon() end
  if not (win and win:IsShown()) then return end
  local y, n, nh = 0, 0, 0
  for _, g in ipairs(S.GROUPS) do
    local list = {}
    for _, e in ipairs(S.LIST) do
      local grp = (e.solved == false) and "unsolved" or (e.group or "gear")
      if grp == g[1] then list[#list + 1] = e end
    end
    if #list > 0 then
      nh = nh + 1
      local h = head(nh)
      h:ClearAllPoints(); h:SetPoint("TOPLEFT", 6, -y - 4); h:SetText(L[g[2]]); h:Show()
      y = y + 22
      for _, e in ipairs(list) do
        n = n + 1
        local r = rowFrame(n)
        local ok, why = S.Can(e)
        local cur = Q.char.xmode == e.key
        r.e, r.why = e, (not ok) and why or nil
        r.icon:SetTexture(S.Icon(e))
        if r.icon.SetDesaturated then r.icon:SetDesaturated(not ok) end
        r.name:SetText((cur and "|cffffd100> |r" or "") .. (ok and L[e.name] or ("|cff8a8a8a" .. L[e.name] .. "|r")))
        r.sub:SetText((e.reward and L[e.reward] or "") .. ((why and ("  -  " .. why)) or ""))
        r.tip = cur and L["Secrets mode is on for this one - click to leave it"]
          or (ok and L["Click: the route does only this secret"]) or L["Can't be routed for you right now"]
        r:RegisterForClicks("AnyUp")
        r:SetScript("OnClick", function(_, btn)
          if btn == "RightButton" then
            if not e.got then S.MarkDone(e.key, not (Q.char.secretDone and Q.char.secretDone[e.key])) end
            return
          end
          if cur then S.Mode(nil) elseif ok then S.Mode(e.key) end
        end)
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", 0, 0); r:Show()
        y = y + 36
      end
    end
  end
  for i = n + 1, #rows do rows[i]:Hide() end
  for i = nh + 1, #heads do heads[i]:Hide() end
  win.body:SetHeight(math.max(1, y))
  local on = Q.char.xmode ~= nil
  win.all:SetText(Q.char.xmode == "all" and L["Leave secrets mode"] or L["Route all secrets"])
  win.off:SetShown(on and Q.char.xmode ~= "all")
  win.note:SetText(on and L("Secrets mode: %s", S.ModeName(Q.char.xmode))
    or L["Secrets stay out of your route unless your mode has them. Pick one, or all of them, and the route does only that."])
end
-- what the mouse says about a secret in the big window: its reward, its steps (done ones ticked)
function S.TipLines(e, why, tip)
  local t = { L[e.name] }
  if e.reward then t[#t + 1] = L[e.reward] end
  if e.desc then t[#t + 1] = L[e.desc] end
  if why then t[#t + 1] = "|cffff8080" .. why .. "|r" end
  local fac = UnitFactionGroup and UnitFactionGroup("player")
  local n = 0
  for i, s in ipairs(e.steps or {}) do
    if not (s.f and fac and s.f ~= fac) then
      n = n + 1
      t[#t + 1] = (S.StepDone(e, i) and "|cff7fdc5a+|r |cff8c8c8c" or "|cffffd100" .. n .. ".|r |cffd9d9d9") .. L[s.text] .. "|r"
    end
  end
  t[#t + 1] = tip
  if not e.got then t[#t + 1] = L["Right-click: mark it done / not done (the game can't tell for this one)"] end
  return t
end
function S.Show()
  if Q.Hub and Q.Hub.Take("secrets") then return end
  local T = Q.T
  if not win then
    win = T.Window("QuesticusSecrets", 380, 520, "Secrets", nil)
    win.note = T.Text(win, 11, T.c.dim)
    win.note:SetPoint("TOPLEFT", 14, -32)
    win.note:SetPoint("RIGHT", -14, 0)
    win.note:SetJustifyH("LEFT")
    win.scroll = CreateFrame("ScrollFrame", nil, win)
    win.scroll:SetPoint("TOPLEFT", 8, -62)
    win.scroll:SetPoint("BOTTOMRIGHT", -8, 40)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(364, 1)
    win.scroll:SetScrollChild(win.body)
    T.Scrolls(win.scroll, win.body, 40)
    win.all = T.Button(win, L["Route all secrets"], 150, 22)
    win.all:SetPoint("BOTTOMLEFT", 12, 10)
    win.all:SetScript("OnClick", function() S.Mode(Q.char.xmode ~= "all" and "all" or nil) end)
    win.off = T.Button(win, L["Leave secrets mode"], 150, 22)
    win.off:SetPoint("LEFT", win.all, "RIGHT", 8, 0)
    win.off:SetScript("OnClick", function() S.Mode(nil) end)
  end
  if Q.Bosses and Q.Bosses.Front then Q.Bosses.Front(win) else win:Show() end
  S.Refresh()
end
function S.Toggle()
  if Q.Hub and Q.Hub.Flip("secrets") then return end
  if win and win:IsShown() then win:Hide() else S.Show() end
end
Q:On("QC_QUESTS_CHANGED", function() if S.Refresh then S.Refresh() end end)
Q:On("QC_PLAN_UPDATED", function() if S.Refresh then S.Refresh() end end)
Q:Command("secrets", "secrets: every hidden quest chain and collectible - route one, or all of them", function() S.Toggle() end)
