-- Questicus stat weights: what one point of each stat is worth, per class and spec, at your level.
--
-- Everything is counted in one unit: melee and tanks in points of attack power (tanks: of a point of attack power's
-- worth of threat and staying alive), hunters in ranged attack power, casters in spell power, healers in healing. So a
-- weight of 2 for Strength says "one Strength does as much as 2 attack power".
--
-- Where the numbers come from (level 60):
--   sim   = WoWSims Forever's published weights (github.com/wowsims/forever, MIT - see THIRD-PARTY.md), read
--           2026-12-22; their Strength / Agility / Intellect include Blessing of Kings, taken out here (/ 1.1)
--   run   = no published weights: Questicus' own run of that simulator (2026-12-22, commit 0265655, its class setups and gear
--           sets, 20,000 fights of 3 minutes; mages with Frostfire, Fireball ... each on its own, warlocks per demon build).
--           The same run comes within a fifth of the published numbers for Elemental Shamans. Frost's hit is the guides' (its
--           gear sets are at the cap). Healers are rough: 4,000 fights of 45 s and of 2 min and the middle of the two,
--           since what mana is worth depends on how long you heal; the simulator has no gear for Restoration Shamans, so
--           they wore a set and talents put together by hand
--   est   = the simulator can't play it yet (Restoration Druid): worked out from the closest class that has numbers
-- (single numbers a source leaves out are estimates too: a wand's damage for casters, a hunter's mana per 5. The hunter's
-- ranged damage per second also holds the simulator's worth of a harder single shot)
-- Below 60 there is no simulator. Two things change, and both are how the guides and other gear addons do it too:
--   * 1% hit, crit, expertise, haste ... is worth a share of the damage you do, and that grows with your level: its
--     weight is level / 60 of the level 60 one (never less than level 5's)
--   * you fight alone: Stamina, Spirit, mana and a wand save you time between fights. LOW holds those worths up to
--     level 20; from there they slide to the level 60 number
local Q = Questicus
local GW = {}
Q.GearWeights = GW

-- the specs of each class, in talent order: { key, name, what it is }. You pick yours (survey, Options > Stat weights,
-- gear guide); it's never guessed. user 2026-12-22: "you forgot to break it down for each spec, its assuming / mixing
-- specs gear, resto vs elemental is completely different gear and this applies to all classes"
GW.SPECS = {
  WARRIOR = { { "arms", "Arms", "melee" }, { "fury", "Fury", "melee" }, { "fury2h", "Fury (two-handed)", "melee" }, { "prot", "Protection", "tank" } },
  PALADIN = { { "holy", "Holy", "heal" }, { "prot", "Protection", "tank" }, { "ret", "Retribution", "melee" } },
  HUNTER = { { "bm", "Beast Mastery", "ranged" }, { "mm", "Marksmanship", "ranged" }, { "sv", "Survival", "ranged" }, { "svm", "Survival (melee)", "melee" } },
  ROGUE = { { "assa", "Assassination", "agile" }, { "combat", "Combat", "agile" }, { "sub", "Subtlety", "agile" } },
  PRIEST = { { "disc", "Discipline", "heal" }, { "holy", "Holy", "heal" }, { "shadow", "Shadow", "caster" } },
  SHAMAN = { { "ele", "Elemental", "caster" }, { "enh", "Enhancement", "melee" }, { "resto", "Restoration", "heal" } },
  MAGE = { { "arcane", "Arcane", "caster" }, { "fire", "Fire", "caster" }, { "frost", "Frost", "caster" } },
  WARLOCK = { { "aff", "Affliction", "caster" }, { "demo", "Demonology", "caster" }, { "destro", "Destruction", "caster" } },
  DRUID = { { "balance", "Balance", "caster" }, { "cat", "Feral (cat)", "agile" }, { "bear", "Feral (bear)", "tank" }, { "resto", "Restoration", "heal" } },
}
-- what a spec is ("melee", "agile", "ranged", "caster", "heal", "tank"); up to 0.9.050 you picked one of those instead of
-- a spec: such a choice goes on working as it is (GW.PLAIN) until you pick your spec
function GW.Kind(class, key)
  for _, s in ipairs(GW.SPECS[class] or {}) do if s[1] == key then return s[3] end end
  return key
end
function GW.IsSpec(class, key)
  for _, s in ipairs(GW.SPECS[class] or {}) do if s[1] == key then return true end end
  return false
end

-- melee: HIT up to the cap, then HITOVER; ODPS = damage per second of an off-hand weapon. FIRE, FROST ...: spell damage of
-- that school only
local SHOOT = { src = "sim", AGI = 2.65, INT = 2.1, SPI = 0.55, RAP = 1, AP = 1, CRIT = 36, HIT = 39, HITOVER = 0, HASTE = 2.1,
  MP5 = 1.9, RDPS = 9.5, DPS = 0.5, ODPS = 0.2, STA = 0.25, ARMOR = 0.01 }
GW.AT60 = {
  WARRIOR = {
    arms = { src = "sim", STR = 2.0, AGI = 1.6, AP = 1, CRIT = 32, HIT = 50, HITOVER = 0, EXP = 16, HASTE = 1.3,
      DPS = 16.7, ODPS = 2.7, STA = 0.25, ARMOR = 0.01 },
    -- (two one-handers: white swings keep missing past the cap, so hit keeps some worth)
    fury = { src = "sim", STR = 2.0, AGI = 1.55, AP = 1, CRIT = 32, HIT = 50, HITOVER = 17, EXP = 23, HASTE = 1.8,
      DPS = 12.6, ODPS = 2.7, STA = 0.25, ARMOR = 0.01 },
    fury2h = { src = "sim", STR = 2.0, AGI = 1.75, AP = 1, CRIT = 36, HIT = 52, HITOVER = 0, EXP = 23, HASTE = 2.1,
      DPS = 13.9, STA = 0.25, ARMOR = 0.01 },
    prot = { src = "sim", STA = 1.15, STR = 0.57, AGI = 0.55, AP = 0.27, ARMOR = 0.08, DEF = 0.5, DODGE = 3.4, PARRY = 4,
      BLOCKPCT = 0.5, BLOCK = 0.8, EXP = 20, HIT = 4, HITOVER = 0, CRIT = 6.5, HASTE = 0.27, DPS = 1.4, ODPS = 0.5, HP5 = 0.1 },
  },
  PALADIN = {
    ret = { src = "sim", STR = 2.2, AGI = 1.75, INT = 1.35, AP = 1, SP = 1.95, SDMG = 1.95, HOLY = 1.6, CRIT = 38, HIT = 77,
      HITOVER = 5, EXP = 54, HASTE = 3.5, DPS = 14.1, STA = 0.25, ARMOR = 0.01 },
    -- (staying alive as for the Protection Warrior: armor and block came out the same in our run, avoidance higher. Threat from our run, spell power
    -- above all, but not all of it: counted in full, gear without any defense would win)
    prot = { src = "run", STA = 1.15, STR = 0.59, AGI = 0.55, AP = 0.27, SP = 1, SDMG = 1, HOLY = 1, ARMOR = 0.08, DEF = 0.5,
      DODGE = 3.4, PARRY = 4, BLOCKPCT = 1, BLOCK = 0.8, EXP = 20, HIT = 10, HITOVER = 0, CRIT = 6.5, HASTE = 0.3, INT = 0.1, DPS = 2.6, HP5 = 0.1 },
    holy = { src = "run", HEAL = 1, SP = 1, INT = 2.3, SPI = 0.5, MP5 = 2.2, CRIT = 19, HASTE = 0.6, STA = 0.25, ARMOR = 0.002 },
  },
  HUNTER = {
    -- (one set of numbers for everyone who shoots from range: the simulator uses it for its Beast Mastery, Marksmanship and
    -- ranged Survival builds alike. Attack power on gear counts for ranged attacks too)
    bm = SHOOT, mm = SHOOT, sv = SHOOT,
    -- (Survival in melee with two weapons: expertise and the weapons in hand count)
    svm = { src = "sim", AGI = 2.65, STR = 1.0, INT = 1.85, AP = 1.4, RAP = 0.4, CRIT = 46, HIT = 68, HITOVER = 10, EXP = 54, HASTE = 2.4,
      MP5 = 0.65, DPS = 12, ODPS = 3.3, RDPS = 1.0, STA = 0.25, ARMOR = 0.01 },
  },
  ROGUE = {
    assa = { src = "sim", AGI = 1.87, STR = 1.0, AP = 1, CRIT = 28, HIT = 28, HITOVER = 28, EXP = 28, HASTE = 1.9, DPS = 8.4,
      ODPS = 4.2, STA = 0.25, ARMOR = 0.01 },
    combat = { src = "sim", AGI = 1.8, STR = 1.0, AP = 1, CRIT = 24, HIT = 24, HITOVER = 24, EXP = 25, HASTE = 1.7, DPS = 10.6,
      ODPS = 2.9, STA = 0.25, ARMOR = 0.01 },
    sub = { src = "sim", AGI = 1.75, STR = 1.0, AP = 1, CRIT = 23, HIT = 21, HITOVER = 21, EXP = 24, HASTE = 1.4, DPS = 10.5,
      ODPS = 2.3, STA = 0.25, ARMOR = 0.01 },
  },
  PRIEST = {
    shadow = { src = "sim", SP = 1, SDMG = 1, SHADOW = 1, INT = 0.25, SPI = 0.1, HIT = 12, HITOVER = 0, CRIT = 14, HASTE = 0.1, MP5 = 0.1, WDPS = 1,
      STA = 0.25, ARMOR = 0.002 },
    disc = { src = "sim", HEAL = 1, SP = 1, INT = 0.18, SPI = 0.14, MP5 = 0.4, CRIT = 9.8, HASTE = 0.15, STA = 0.25, ARMOR = 0.002 },
    holy = { src = "sim", HEAL = 1, SP = 1, INT = 0.32, SPI = 0.27, MP5 = 0.6, CRIT = 4.2, HASTE = 0.5, STA = 0.25, ARMOR = 0.002 },
  },
  SHAMAN = {
    enh = { src = "sim", STR = 2.0, AGI = 1.4, INT = 2.0, SPI = 0.3, AP = 1, SP = 1.4, SDMG = 1.4, NATURE = 0.7, FIRE = 0.7, CRIT = 41, HIT = 77,
      HITOVER = 5, EXP = 50, HASTE = 2.5, DPS = 14.4, STA = 0.25, ARMOR = 0.01 },
    ele = { src = "sim", SP = 1, SDMG = 1, NATURE = 0.7, FIRE = 0.3, INT = 0.2, SPI = 0.02, HIT = 12, HITOVER = 0, CRIT = 8.5, HASTE = 1.2,
      MP5 = 0.1, STA = 0.25, ARMOR = 0.002 },
    resto = { src = "run", HEAL = 1, SP = 1, INT = 0.35, SPI = 0.15, MP5 = 0.5, CRIT = 5.7, HASTE = 1.0, STA = 0.25, ARMOR = 0.002 },
  },
  MAGE = {
    arcane = { src = "run", SP = 1, SDMG = 1, ARCANE = 0.9, FIRE = 0.1, INT = 0.9, SPI = 0.29, HIT = 15, HITOVER = 0, CRIT = 11, HASTE = 0, MP5 = 0.36, WDPS = 2,
      STA = 0.25, ARMOR = 0.002 },
    -- (haste: worth nothing with Fireball, .7 with Frostfire Bolt)
    fire = { src = "run", SP = 1, SDMG = 1, FIRE = 0.9, ARCANE = 0.1, INT = 0.5, SPI = 0.2, HIT = 16, HITOVER = 0, CRIT = 13, HASTE = 0.2, MP5 = 0.4, WDPS = 2,
      STA = 0.25, ARMOR = 0.002 },
    frost = { src = "run", SP = 1, SDMG = 1, FROST = 1, INT = 0.43, SPI = 0.2, HIT = 12, HITOVER = 0, CRIT = 9.5, HASTE = 1.05, MP5 = 0.6, WDPS = 2,
      STA = 0.25, ARMOR = 0.002 },
  },
  WARLOCK = {
    aff = { src = "run", SP = 1, SDMG = 1, SHADOW = 1, INT = 0.22, SPI = 0.01, HIT = 6.3, HITOVER = 0, CRIT = 10.8, HASTE = 0.4, MP5 = 0.1, WDPS = 1,
      STA = 0.35, ARMOR = 0.002 },
    demo = { src = "run", SP = 1, SDMG = 1, SHADOW = 0.6, FIRE = 0.4, INT = 0.36, SPI = 0.08, HIT = 13, HITOVER = 0, CRIT = 11, HASTE = 0.8, MP5 = 0.3, WDPS = 1,
      STA = 0.4, ARMOR = 0.002 },
    destro = { src = "run", SP = 1, SDMG = 1, SHADOW = 0.3, FIRE = 0.7, INT = 0.35, SPI = 0.14, HIT = 11, HITOVER = 0, CRIT = 10, HASTE = 0.65, MP5 = 0.35, WDPS = 1,
      STA = 0.3, ARMOR = 0.002 },
  },
  DRUID = {
    cat = { src = "sim", STR = 2.2, AGI = 2.5, AP = 1, FAP = 1, INT = 0.2, SPI = 0.1, CRIT = 30, HIT = 23, HITOVER = 0, EXP = 22,
      HASTE = 0.85, DPS = 8.9, STA = 0.25, ARMOR = 0.01 },
    balance = { src = "sim", SP = 1, SDMG = 1, ARCANE = 0.6, NATURE = 0.4, INT = 0.2, SPI = 0.02, HIT = 11.5, HITOVER = 0, CRIT = 10, HASTE = 1,
      MP5 = 0.1, STA = 0.25, ARMOR = 0.002 },
    resto = { src = "est", HEAL = 1, SP = 1, INT = 0.4, SPI = 0.4, MP5 = 0.8, CRIT = 6, STA = 0.25, ARMOR = 0.002 },
    bear = { src = "sim", STA = 1.0, STR = 0.42, AGI = 0.4, AP = 0.21, FAP = 0.21, ARMOR = 0.2, DEF = 1.9, DODGE = 2.7, EXP = 21, HIT = 7,
      HITOVER = 0, CRIT = 4.8, HASTE = 0.15, DPS = 2.9, HP5 = 0.05 },
  },
}
-- no spec picked: the spec that stands for such a choice, with every school the class uses
GW.PLAIN = {
  WARRIOR = { melee = "arms", melee_dw = "fury", tank = "prot" }, PALADIN = { melee = "ret", heal = "holy", tank = "prot" },
  HUNTER = { ranged = "mm" }, ROGUE = { agile = "combat" }, PRIEST = { caster = "shadow", heal = "holy" },
  SHAMAN = { melee = "enh", caster = "ele", heal = "resto" }, MAGE = { caster = "arcane" }, WARLOCK = { caster = "aff" },
  DRUID = { agile = "cat", caster = "balance", heal = "resto", tank = "bear" },
}
local ANY = { MAGE = { "ARCANE", "FIRE", "FROST" }, WARLOCK = { "SHADOW", "FIRE" }, PRIEST = { "SHADOW", "HOLY" } }
for class, t in pairs(GW.PLAIN) do
  for kind, spec in pairs(t) do
    local w = {}
    for k, v in pairs(GW.AT60[class][spec]) do w[k] = v end
    if GW.Kind(class, spec) == "caster" then for _, k in ipairs(ANY[class] or {}) do w[k] = 1 end end
    GW.AT60[class][kind] = w
  end
end
GW.AT60.SHAMAN.melee.FROST = 0.7         -- (as before specs could be picked)
-- up to level 20, on your own (these replace the level 60 number; a stat not here keeps it at every level)
local PHYS = { STA = 0.7, SPI = 0.15, HP5 = 0.3, ARMOR = 0.012 }
local MANA = { STA = 0.6, INT = 0.7, SPI = 0.55, MP5 = 1.2, HP5 = 0.2, WDPS = 3.5, ARMOR = 0.004 }
GW.LOW = {
  melee = PHYS, melee_dw = PHYS, agile = PHYS,
  ranged = { STA = 0.7, INT = 0.5, SPI = 0.3, MP5 = 1, HP5 = 0.3, ARMOR = 0.012 },
  caster = MANA,
  heal = { STA = 0.5, INT = 0.7, SPI = 0.6, MP5 = 1.2, WDPS = 2, ARMOR = 0.004 },
  tank = { HP5 = 0.4 },
}
-- (a paladin's and an enhancement shaman's Intellect: worth this much through talents you get late)
GW.LOWCLASS = {
  PALADIN = { melee = { INT = 0.3, SP = 0.5, SDMG = 0.5, HOLY = 0.5 } },
  SHAMAN = { melee = { INT = 0.35, SP = 0.4, SDMG = 0.4, NATURE = 0.3, FIRE = 0.3 } },
}
-- worth a share of your damage: grows with your level
GW.SHARE = { CRIT = true, HIT = true, HITOVER = true, EXP = true, HASTE = true, DODGE = true, PARRY = true, BLOCKPCT = true }
GW.LOW_LEVEL, GW.TOP_LEVEL = 20, 60

-- how much hit / expertise from gear still counts, in %. Against enemies of your own level while levelling; against
-- raid bosses at 60. A rogue's white swings gain from hit far past the cap (dual wield misses 19% more)
function GW.HitCap(class, role, level)
  role = GW.Kind(class, role)
  if role == "heal" then return 0 end
  local top = level >= GW.TOP_LEVEL
  if role == "caster" then return top and 17 or 4 end
  if class == "ROGUE" then return top and 27 or 24 end
  return top and 8 or 5
end
function GW.ExpCap(level) return level >= GW.TOP_LEVEL and 6.5 or 5 end

local cache = {}
-- the weights of a class and spec (or, none picked, a role) at a level; dual = two one-handers worn. nil for a class / role with no table
function GW.For(class, role, level, dual)
  local all = GW.AT60[class]
  local key = (dual and all and all[role .. "_dw"]) and (role .. "_dw") or role
  local top = all and all[key]
  if not top then return nil end
  level = math.max(1, math.min(GW.TOP_LEVEL, level or 1))
  local id = class .. key .. level
  if cache[id] then return cache[id], top.src end
  local kind = GW.Kind(class, role)
  local low = GW.LOW[kind] or {}
  local mine = GW.LOWCLASS[class] and GW.LOWCLASS[class][kind] or {}
  local t = math.max(0, math.min(1, (level - GW.LOW_LEVEL) / (GW.TOP_LEVEL - GW.LOW_LEVEL)))
  local share = math.max(5, level) / GW.TOP_LEVEL
  local w = {}
  local function put(k)
    if k == "src" or w[k] then return end
    local hi, lo = top[k] or 0, mine[k] or low[k]
    local v = lo and (lo + (hi - lo) * t) or hi
    if GW.SHARE[k] then v = v * share end
    w[k] = v
  end
  for k in pairs(top) do put(k) end
  local wand = class == "MAGE" or class == "WARLOCK" or class == "PRIEST"
  for k in pairs(low) do if k ~= "WDPS" or wand then put(k) end end
  cache[id] = w
  return w, top.src
end
