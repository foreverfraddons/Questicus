-- Questicus stat weights: what one point of each stat is worth, per class and role, at your level.
--
-- Everything is counted in one unit: melee and tanks in points of attack power (tanks: of a point of attack power's
-- worth of threat and staying alive), hunters in ranged attack power, casters in spell power, healers in healing. So a
-- weight of 2 for Strength says "one Strength does as much as 2 attack power".
--
-- Where the numbers come from (level 60):
--   sim   = WoWSims Forever's published weights (github.com/wowsims/forever, MIT - see THIRD-PARTY.md), read
--           2026-12-22; their Strength / Agility / Intellect include Blessing of Kings, taken out here (/ 1.1)
--   guide = published class guides (timesaver.gg, December 2026)
--   est   = no published numbers: worked out from the closest class that has them
-- (single numbers a source leaves out are estimates too: a mage's and warlock's haste, a hunter's mana per 5. The hunter's
-- ranged damage per second also holds the simulator's worth of a harder single shot)
-- Below 60 there is no simulator. Two things change, and both are how the guides and other gear addons do it too:
--   * 1% hit, crit, expertise, haste ... is worth a share of the damage you do, and that grows with your level: its
--     weight is level / 60 of the level 60 one (never less than level 5's)
--   * you fight alone: Stamina, Spirit, mana and a wand save you time between fights. LOW holds those worths up to
--     level 20; from there they slide to the level 60 number
local Q = Questicus
local GW = {}
Q.GearWeights = GW

-- melee: HIT up to the cap, then HITOVER; ODPS = damage per second of an off-hand weapon
GW.AT60 = {
  WARRIOR = {
    melee = { src = "sim", STR = 2.0, AGI = 1.6, AP = 1, CRIT = 32, HIT = 50, HITOVER = 0, EXP = 16, HASTE = 1.3,
      DPS = 16.7, ODPS = 2.7, STA = 0.25, ARMOR = 0.01 },
    -- (two one-handers: white swings keep missing past the cap, so hit keeps some worth)
    melee_dw = { src = "sim", STR = 2.0, AGI = 1.55, AP = 1, CRIT = 32, HIT = 50, HITOVER = 17, EXP = 23, HASTE = 1.8,
      DPS = 12.6, ODPS = 2.7, STA = 0.25, ARMOR = 0.01 },
    tank = { src = "sim", STA = 1.15, STR = 0.57, AGI = 0.55, AP = 0.27, ARMOR = 0.08, DEF = 0.5, DODGE = 3.4, PARRY = 4,
      BLOCKPCT = 0.5, BLOCK = 0.8, EXP = 20, HIT = 4, HITOVER = 0, CRIT = 6.5, HASTE = 0.27, DPS = 1.4, ODPS = 0.5, HP5 = 0.1 },
  },
  PALADIN = {
    melee = { src = "sim", STR = 2.2, AGI = 1.75, INT = 1.35, AP = 1, SP = 1.95, SDMG = 1.95, SCHOOL = 1.6, CRIT = 38, HIT = 77,
      HITOVER = 5, EXP = 54, HASTE = 3.5, DPS = 14.1, STA = 0.25, ARMOR = 0.01 },
    tank = { src = "est", STA = 1.15, STR = 0.57, AGI = 0.55, AP = 0.27, SP = 0.6, SDMG = 0.6, SCHOOL = 0.6, ARMOR = 0.08, DEF = 0.5,
      DODGE = 3.4, PARRY = 4, BLOCKPCT = 1, BLOCK = 0.8, EXP = 14, HIT = 5, HITOVER = 0, CRIT = 4, INT = 0.1, DPS = 1.4, HP5 = 0.1 },
    heal = { src = "est", HEAL = 1, SP = 1, INT = 0.5, SPI = 0.1, MP5 = 0.8, CRIT = 10, STA = 0.25, ARMOR = 0.002 },
  },
  HUNTER = {
    ranged = { src = "sim", AGI = 2.65, INT = 2.1, SPI = 0.55, RAP = 1, AP = 1, CRIT = 36, HIT = 39, HITOVER = 0, HASTE = 2.1,
      MP5 = 1.9, RDPS = 9.5, DPS = 0.5, ODPS = 0.2, STA = 0.25, ARMOR = 0.01 },
  },
  ROGUE = {
    agile = { src = "sim", AGI = 1.8, STR = 1.0, AP = 1, CRIT = 24, HIT = 26, HITOVER = 26, EXP = 25, HASTE = 1.7, DPS = 10.6,
      ODPS = 2.9, STA = 0.25, ARMOR = 0.01 },
  },
  PRIEST = {
    caster = { src = "sim", SP = 1, SDMG = 1, SCHOOL = 1, INT = 0.25, SPI = 0.1, HIT = 12, HITOVER = 0, CRIT = 14, HASTE = 0.1, MP5 = 0.1, WDPS = 1,
      STA = 0.25, ARMOR = 0.002 },
    heal = { src = "sim", HEAL = 1, SP = 1, INT = 0.32, SPI = 0.27, MP5 = 0.6, CRIT = 4.2, HASTE = 0.5, STA = 0.25, ARMOR = 0.002 },
  },
  SHAMAN = {
    melee = { src = "sim", STR = 2.0, AGI = 1.4, INT = 2.0, SPI = 0.3, AP = 1, SP = 1.4, SDMG = 1.4, SCHOOL = 0.7, CRIT = 41, HIT = 77,
      HITOVER = 5, EXP = 50, HASTE = 2.5, DPS = 14.4, STA = 0.25, ARMOR = 0.01 },
    caster = { src = "sim", SP = 1, SDMG = 1, SCHOOL = 0.7, INT = 0.2, SPI = 0.02, HIT = 12, HITOVER = 0, CRIT = 8.5, HASTE = 1.2,
      MP5 = 0.1, STA = 0.25, ARMOR = 0.002 },
    heal = { src = "guide", HEAL = 1, SP = 1, INT = 0.5, SPI = 0.3, MP5 = 0.8, CRIT = 10, STA = 0.25, ARMOR = 0.002 },
  },
  MAGE = {
    caster = { src = "guide", SP = 1, SDMG = 1, SCHOOL = 1, INT = 0.55, SPI = 0.25, HIT = 12, HITOVER = 0, CRIT = 10, HASTE = 0.6, MP5 = 1, WDPS = 2,
      STA = 0.25, ARMOR = 0.002 },
  },
  WARLOCK = {
    caster = { src = "est", SP = 1, SDMG = 1, SCHOOL = 1, INT = 0.3, SPI = 0.1, HIT = 12, HITOVER = 0, CRIT = 10, HASTE = 0.6, MP5 = 0.4, WDPS = 1,
      STA = 0.35, ARMOR = 0.002 },
  },
  DRUID = {
    agile = { src = "sim", STR = 2.2, AGI = 2.5, AP = 1, FAP = 1, INT = 0.2, SPI = 0.1, CRIT = 30, HIT = 23, HITOVER = 0, EXP = 22,
      HASTE = 0.85, DPS = 8.9, STA = 0.25, ARMOR = 0.01 },
    caster = { src = "sim", SP = 1, SDMG = 1, SCHOOL = 0.6, INT = 0.2, SPI = 0.02, HIT = 11.5, HITOVER = 0, CRIT = 10, HASTE = 1,
      MP5 = 0.1, STA = 0.25, ARMOR = 0.002 },
    heal = { src = "est", HEAL = 1, SP = 1, INT = 0.4, SPI = 0.4, MP5 = 0.8, CRIT = 6, STA = 0.25, ARMOR = 0.002 },
    tank = { src = "sim", STA = 1.0, STR = 0.42, AGI = 0.4, AP = 0.21, FAP = 0.21, ARMOR = 0.2, DEF = 1.9, DODGE = 2.7, EXP = 21, HIT = 7,
      HITOVER = 0, CRIT = 4.8, HASTE = 0.15, DPS = 2.9, HP5 = 0.05 },
  },
}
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
  PALADIN = { melee = { INT = 0.3, SP = 0.5, SDMG = 0.5, SCHOOL = 0.5 } },
  SHAMAN = { melee = { INT = 0.35, SP = 0.4, SDMG = 0.4, SCHOOL = 0.3 } },
}
-- worth a share of your damage: grows with your level
GW.SHARE = { CRIT = true, HIT = true, HITOVER = true, EXP = true, HASTE = true, DODGE = true, PARRY = true, BLOCKPCT = true }
GW.LOW_LEVEL, GW.TOP_LEVEL = 20, 60

-- how much hit / expertise from gear still counts, in %. Against enemies of your own level while levelling; against
-- raid bosses at 60. A rogue's white swings gain from hit far past the cap (dual wield misses 19% more)
function GW.HitCap(class, role, level)
  if role == "heal" then return 0 end
  local top = level >= GW.TOP_LEVEL
  if role == "caster" then return top and 17 or 4 end
  if class == "ROGUE" then return top and 27 or 24 end
  return top and 8 or 5
end
function GW.ExpCap(level) return level >= GW.TOP_LEVEL and 6.5 or 5 end

local cache = {}
-- the weights of a class and role at a level; dual = two one-handers worn. nil for a class / role with no table
function GW.For(class, role, level, dual)
  local all = GW.AT60[class]
  local key = (dual and all and all[role .. "_dw"]) and (role .. "_dw") or role
  local top = all and all[key]
  if not top then return nil end
  level = math.max(1, math.min(GW.TOP_LEVEL, level or 1))
  local id = class .. key .. level
  if cache[id] then return cache[id], top.src end
  local low = GW.LOW[key] or {}
  local mine = GW.LOWCLASS[class] and GW.LOWCLASS[class][role] or {}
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
