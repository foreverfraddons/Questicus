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
--           they wore a set and talents put together by hand. What healers use now is "fight"
--   fight = healers (user 2026-12-23: "a big heal is great but if you can't keep healing through the whole fight your useless ...
--           there should be a balance of the two"): GW.MANA below. Healing itself from the simulator's spells and the
--           guides' coefficients; mana by what it lets you cast in a boss fight of 5 minutes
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
-- PvP has weights of its own for every spec: the same key with "@pvp" behind it (GW.PVP further down)
function GW.Spec(key) return (tostring(key or ""):gsub("@pvp$", "")) end
function GW.IsPvp(key) return tostring(key or ""):find("@pvp", 1, true) ~= nil end
function GW.Kind(class, key)
  key = GW.Spec(key)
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
    prot = { src = "sim", STA = 1.15, STR = 0.57, AGI = 0.55, AP = 0.27, ARMOR = 0.08, DEF = 1, DODGE = 3.4, PARRY = 4,
      DEFOVER = 0.5, BLOCKPCT = 0.5, BLOCK = 0.8, EXP = 20, HIT = 4, HITOVER = 0, CRIT = 6.5, HASTE = 0.27, DPS = 1.4, ODPS = 0.5, HP5 = 0.1 },
  },
  PALADIN = {
    ret = { src = "sim", STR = 2.2, AGI = 1.75, INT = 1.35, AP = 1, SP = 1.95, SDMG = 1.95, HOLY = 1.6, CRIT = 38, HIT = 77,
      HITOVER = 5, EXP = 54, HASTE = 3.5, DPS = 14.1, STA = 0.25, ARMOR = 0.01 },
    -- (staying alive as for the Protection Warrior: armor and block came out the same in our run, avoidance higher. Threat from our run, spell power
    -- above all, but not all of it: counted in full, gear without any defense would win)
    prot = { src = "run", STA = 1.15, STR = 0.59, AGI = 0.55, AP = 0.27, SP = 1, SDMG = 1, HOLY = 1, ARMOR = 0.08, DEF = 1, DEFOVER = 0.5,
      DODGE = 3.4, PARRY = 4, BLOCKPCT = 1, BLOCK = 0.8, EXP = 20, HIT = 10, HITOVER = 0, CRIT = 6.5, HASTE = 0.3, INT = 0.1, DPS = 2.6, HP5 = 0.1 },
    holy = { src = "fight", HEAL = 1, SP = 1, INT = 0.25, CRIT = 13, HASTE = 0.6, STA = 0.25, ARMOR = 0.002 },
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
    disc = { src = "fight", HEAL = 1, SP = 1, INT = 0.2, CRIT = 12, HASTE = 0.3, STA = 0.25, ARMOR = 0.002 },
    holy = { src = "fight", HEAL = 1, SP = 1, INT = 0.15, SPI = 0.25, CRIT = 9, HASTE = 0.5, STA = 0.25, ARMOR = 0.002 },
  },
  SHAMAN = {
    enh = { src = "sim", STR = 2.0, AGI = 1.4, INT = 2.0, SPI = 0.3, AP = 1, SP = 1.4, SDMG = 1.4, NATURE = 0.7, FIRE = 0.7, CRIT = 41, HIT = 77,
      HITOVER = 5, EXP = 50, HASTE = 2.5, DPS = 14.4, STA = 0.25, ARMOR = 0.01 },
    ele = { src = "sim", SP = 1, SDMG = 1, NATURE = 0.7, FIRE = 0.3, INT = 0.2, SPI = 0.02, HIT = 12, HITOVER = 0, CRIT = 8.5, HASTE = 1.2,
      MP5 = 0.1, STA = 0.25, ARMOR = 0.002 },
    resto = { src = "fight", HEAL = 1, SP = 1, INT = 0.13, CRIT = 8, HASTE = 1.0, STA = 0.25, ARMOR = 0.002 },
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
    resto = { src = "fight", HEAL = 1, SP = 1, INT = 0.13, SPI = 0.05, CRIT = 8, HASTE = 0.5, STA = 0.25, ARMOR = 0.002 },
    bear = { src = "sim", STA = 1.0, STR = 0.42, AGI = 0.4, AP = 0.21, FAP = 0.21, ARMOR = 0.2, DEF = 1.9, DODGE = 2.7, EXP = 21, HIT = 7,
      HITOVER = 0, CRIT = 4.8, HASTE = 0.15, DPS = 2.9, HP5 = 0.05 },
  },
}
-- Healers: what a point gives in mana over a boss fight of 5 minutes, spells going out all the time, and how much mana from
-- gear carries you through it. Up to `goal` a point of mana is worth GW.MANA_SHORT healing (without it you stand there
-- empty), past it GW.MANA_SPARE. Formulas (WoWSims Forever, class guides): 15 mana an Intellect (+10% where the raid
-- builds take that talent), Mana per 5 x 60, a Spirit past the first 50 gives 1/8 mana a second, and as much of that as the
-- talent lets through while casting: 50% (Meditation, Mindfulness, Reflection), 30% (Reverence). A shaman's Water Shield
-- gives a share of the whole pool back at every crit; a paladin's crits pay half the spell; a druid's Spirit also feeds
-- Innervate. REGEN: a set bonus that lets 1% more of Spirit's mana through. The goals: what the
-- published level 60 sets before raids carry (145 Int / 150 Spi / 10 mp5 for a shaman ...)
GW.MANA_SHORT, GW.MANA_SPARE = 0.045, 0.011
GW.MANA = {
  ["SHAMAN:resto"] = { goal = 7400, INT = 22, SPI = 18.75, MP5 = 60, REGEN = 78, CRIT = 145 },
  ["PALADIN:holy"] = { goal = 5000, INT = 16.5, SPI = 11.25, MP5 = 60, REGEN = 78, CRIT = 200 },
  ["PRIEST:disc"] = { goal = 6500, INT = 16.5, SPI = 18.75, MP5 = 60, REGEN = 78 },
  ["PRIEST:holy"] = { goal = 6500, INT = 16.5, SPI = 18.75, MP5 = 60, REGEN = 78 },
  ["DRUID:resto"] = { goal = 9500, INT = 16.5, SPI = 30, MP5 = 60, REGEN = 78 },
}
for key, m in pairs(GW.MANA) do
  local class, spec = key:match("(%a+):(%a+)")
  local w = GW.AT60[class][spec]
  m.drop = {}
  for k, v in pairs(m) do
    if type(v) == "number" and k ~= "goal" then
      w[k] = (w[k] or 0) + v * GW.MANA_SHORT
      -- (the share of the stat's worth that is gone past the goal)
      m.drop[k] = v * (GW.MANA_SHORT - GW.MANA_SPARE) / w[k]
    end
  end
end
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
-- PvP (user 2026-12-23: "do some reasearch for pvp bis lists for each class and spec"): made from the raid numbers. There is no resilience
-- in WoW: Forever, so class guides put Stamina first for casters, healers and tanks (a point of healing is worth 0.6 of a point of it),
-- and after hit, Strength and crit for a warrior, after Agility for a hunter or rogue. Fights are short: haste, Spirit and mana
-- per 5 count half, a big Intellect stays. Nobody can measure these (Blizzard gives none, no simulator fights players): each guide sets them
-- by hand. Ours lie between the published ones, December 2026: foreverdb.net's per spec (Stamina as much as spell power or healing, .9 of a
-- warrior's Strength and a rogue's Agility, .8 of a hunter's, 1.1 for a cat and shamans) and conquestcapped's (Stamina first: for a healer
-- a point of healing is worth .6 of it)
GW.PVP = {
  STA = { ["WARRIOR:arms"] = 1.7, ["WARRIOR:fury"] = 1.7, ["WARRIOR:fury2h"] = 1.7, ["WARRIOR:prot"] = 1.6, ["PALADIN:prot"] = 1.6, ["PALADIN:ret"] = 2.0,
    ["SHAMAN:enh"] = 2.2, ["DRUID:cat"] = 2.4, ["DRUID:bear"] = 1.6 },
  KIND = { melee = 1.7, agile = 1.7, ranged = 1.9, caster = 1.2, heal = 1.35, tank = 1.6 },
  HALF = { HASTE = 0.5, SPI = 0.5, MP5 = 0.5, REGEN = 0.5, DEF = 0.4, HP5 = 0.5 },
}
for class, t in pairs(GW.AT60) do
  local new = {}
  for key, top in pairs(t) do
    local kind, w = GW.Kind(class, key), { src = "pvp" }
    if kind == "melee_dw" then kind = "melee" end
    local spec = GW.PLAIN[class] and GW.PLAIN[class][key] or key
    for k, v in pairs(top) do if k ~= "src" and k ~= "DEFOVER" then w[k] = v * (GW.PVP.HALF[k] or 1) end end
    w.STA = GW.PVP.STA[class .. ":" .. spec] or GW.PVP.KIND[kind] or 1.7
    if kind == "caster" then
      w.INT = math.max(w.INT or 0, 0.6)                 -- (mana and crit: third in the guides)
      w.SPEN = 0.3                                      -- (players bring resistances, bosses hardly)
    elseif kind == "tank" then
      -- (nobody has to hit a tank: what it does itself counts for more)
      for _, k in ipairs({ "STR", "AGI", "AP", "FAP", "CRIT", "HIT" }) do if w[k] then w[k] = w[k] * 1.5 end end
    end
    w.ARMOR = math.max(w.ARMOR or 0, 0.02)
    new[key .. "@pvp"] = w
  end
  for k, w in pairs(new) do t[k] = w end
end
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
GW.SHARE = { CRIT = true, HIT = true, HITOVER = true, EXP = true, HASTE = true, DODGE = true, PARRY = true, BLOCKPCT = true, REGEN = true }
GW.LOW_LEVEL, GW.TOP_LEVEL = 20, 60

-- how much hit / expertise from gear still counts, in %. Against enemies of your own level while levelling; against
-- raid bosses at 60. A rogue's white swings gain from hit far past the cap (dual wield misses 19% more)
-- (hit your talents give in the raid builds: gear needs that much less. WoWSims Forever's talent presets)
GW.TALENT_HIT = { ["MAGE:arcane"] = 6, ["MAGE:fire"] = 6, ["MAGE:frost"] = 6, ["PRIEST:shadow"] = 5, ["WARLOCK:aff"] = 5, ["WARLOCK:demo"] = 1,
  ["WARLOCK:destro"] = 5, ["DRUID:balance"] = 4, ["SHAMAN:ele"] = 5, ["SHAMAN:enh"] = 1, ["PALADIN:ret"] = 3, ["PALADIN:prot"] = 3,
  ["HUNTER:bm"] = 3, ["HUNTER:sv"] = 3, ["HUNTER:svm"] = 3, ["ROGUE:assa"] = 3, ["ROGUE:combat"] = 3, ["ROGUE:sub"] = 1 }
function GW.HitCap(class, role, level)
  local cap = GW.PlainHitCap(class, role, level)
  if level < GW.TOP_LEVEL or cap <= 0 then return cap end
  -- (a player is as easy to hit as anything of your level: 5% for weapons, 4% for spells, a rogue's white swings 24%)
  if GW.IsPvp(role) then
    role = GW.Spec(role)
    cap = math.max(0, GW.PlainHitCap(class, role, level - 1))
    return math.max(0, cap - (GW.TALENT_HIT[class .. ":" .. (GW.PLAIN[class] and GW.PLAIN[class][role] or role)] or 0))
  end
  local spec = GW.PLAIN[class] and GW.PLAIN[class][role] or role
  return cap - (GW.TALENT_HIT[class .. ":" .. spec] or 0)
end
-- Defense from gear, up to where a raid boss can't land critical hits any more: 140 more than you have at 60, 20 of them from
-- Anticipation. nil: no such point (below 60, or a druid)
function GW.DefCap(class, role, level)
  if level < GW.TOP_LEVEL or GW.IsPvp(role) or GW.Kind(class, role) ~= "tank" or class ~= "WARRIOR" and class ~= "PALADIN" then return nil end
  return 120
end
-- the healers' mana goal: only at 60, where the long fights are
function GW.Mana(class, role, level)
  if level < GW.TOP_LEVEL or GW.IsPvp(role) then return nil end
  return GW.MANA[class .. ":" .. (GW.PLAIN[class] and GW.PLAIN[class][role] or role)]
end
function GW.PlainHitCap(class, role, level)
  role = GW.Kind(class, role)
  if role == "heal" then return 0 end
  local top = level >= GW.TOP_LEVEL
  if role == "caster" then return top and 17 or 4 end
  if class == "ROGUE" then return top and 27 or 24 end
  return top and 8 or 5
end
-- "caps must be met when gearing at 60" (user 2026-12-23): the simulator's worth of a percent of hit or expertise alone leaves many
-- specs well short of the cap, as an item with bigger numbers wins by a hair. Up to the cap it counts this much more. Tried on the best
-- outfit of every spec: most get to the cap or near it for one or two percent of their score (twice as much costs 3 to 7)
GW.CAP_PULL = 1.4
function GW.CapFirst(class, role)
  local kind = GW.Kind(class, role)
  return kind == "melee" or kind == "agile" or kind == "ranged" or kind == "caster"
end
function GW.ExpCap(level, role) return level >= GW.TOP_LEVEL and not GW.IsPvp(role) and 6.5 or 5 end

local cache = {}
-- the weights of a class and spec (or, none picked, a role) at a level; dual = two one-handers worn. nil for a class / role with no table
function GW.For(class, role, level, dual)
  local all = GW.AT60[class]
  local dw = GW.Spec(role) .. "_dw" .. (GW.IsPvp(role) and "@pvp" or "")
  local key = dual and all and all[dw] and dw or role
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
  -- (a set bonus that keeps Spirit's mana coming while you cast: 1% of about 200 Spirit's is 1.3 mana per 5)
  if (w.MP5 or 0) > 0 and not top.REGEN then w.REGEN = w.MP5 * 1.3 * share end
  -- (short of the cap at 60: a bit more than the damage alone is worth. A rogue's hit pays the same far past it: left as it is)
  if level >= GW.TOP_LEVEL and GW.CapFirst(class, role) then
    if (w.HIT or 0) > (w.HITOVER or 0) then w.HIT = w.HIT * GW.CAP_PULL end
    if w.EXP then w.EXP = w.EXP * GW.CAP_PULL end
  end
  -- (no critical hits to rule out below 60)
  if level < GW.TOP_LEVEL and w.DEFOVER then w.DEF = w.DEFOVER end
  cache[id] = w
  return w, top.src
end
