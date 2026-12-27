-- Questicus gear advisor: scores items for the character's class and role, finds upgrades among
-- quest rewards and vendor items, and picks the best quest reward.
local Q = Questicus
local L = Q.L
local G = {}
Q.Gear = G
local D = Q.Data

-- ------------------------------------------------------------------ roles and weights
-- (a "role" everywhere below is your spec - "resto", "ele", "fury" ... Weights.lua GW.SPECS; characters set up before
-- specs could be picked may still have what they chose then: "melee", "caster", "heal" ...)
G.ROLES, G.ROLE_NAMES = {}, { melee = "Melee (Strength)", agile = "Melee (Agility)", ranged = "Ranged", caster = "Caster",
  heal = "Healer", tank = "Tank" }
for class, list in pairs(Q.GearWeights.SPECS) do
  G.ROLES[class] = {}
  for i, sp in ipairs(list) do G.ROLES[class][i] = sp[1] end
end
-- the name of a spec (or an old role) of your class, in English: L[...] it
function G.RoleName(role, class)
  role = Q.GearWeights.Spec(role)
  for _, sp in ipairs(Q.GearWeights.SPECS[class or Q.player.class or ""] or {}) do if sp[1] == role then return sp[2] end end
  return G.ROLE_NAMES[role] or role
end
-- picked a spec yet?
function G.SpecPicked() return Q.prefs.role ~= nil and Q.GearWeights.IsSpec(Q.player.class, Q.prefs.role) end
-- your spec: gear, weights, lists and the gear guide follow it. Each spec has a stat priority of its own (setup
-- questions): yours is kept under the spec you leave, the new one's comes back or starts empty
function G.SetSpec(role)
  local pr, old = Q.prefs, G:Role()
  if role ~= old then
    local by = type(pr.statPrioBy) == "table" and pr.statPrioBy or {}
    by[old] = type(pr.statPrio) == "table" and #pr.statPrio > 0 and pr.statPrio or nil
    pr.statPrio, by[role] = by[role] or {}, nil
    pr.statPrioBy = by
  end
  pr.role = role
end
function G.PickSpec(role)
  G.SetSpec(role)
  G:Reset()
  Q:Send("QC_PREFS_CHANGED")
end

-- stat keys from GetItemStats: each of Questicus' stats can come from several of the game's
local S = {
  STR = "ITEM_MOD_STRENGTH_SHORT", AGI = "ITEM_MOD_AGILITY_SHORT", STA = "ITEM_MOD_STAMINA_SHORT",
  INT = "ITEM_MOD_INTELLECT_SHORT", SPI = "ITEM_MOD_SPIRIT_SHORT", ARMOR = { "RESISTANCE0_NAME", "ITEM_MOD_EXTRA_ARMOR_SHORT" },
  AP = "ITEM_MOD_ATTACK_POWER_SHORT", RAP = "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
  FAP = { "ITEM_MOD_FERAL_ATTACK_POWER_SHORT", "ITEM_MOD_MELEE_ATTACK_POWER_SHORT" },
  SP = "ITEM_MOD_SPELL_POWER_SHORT", SDMG = "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
  HEAL = "ITEM_MOD_SPELL_HEALING_DONE_SHORT", SPEN = "ITEM_MOD_SPELL_PENETRATION_SHORT",
  CRIT = { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT", "ITEM_MOD_CRIT_SPELL_RATING_SHORT" },
  HIT = { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT" },
  HASTE = { "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_HASTE_MELEE_RATING_SHORT", "ITEM_MOD_HASTE_RANGED_RATING_SHORT", "ITEM_MOD_HASTE_SPELL_RATING_SHORT" },
  EXP = "ITEM_MOD_EXPERTISE_RATING_SHORT",
  MP5 = { "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_POWER_REGEN0_SHORT" }, HP5 = "ITEM_MOD_HEALTH_REGEN_SHORT",
  DEF = "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", DODGE = "ITEM_MOD_DODGE_RATING_SHORT", PARRY = "ITEM_MOD_PARRY_RATING_SHORT",
  BLOCKPCT = "ITEM_MOD_BLOCK_RATING_SHORT", BLOCK = "ITEM_MOD_BLOCK_VALUE_SHORT", DPS = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
}
G.STATKEYS = S
-- spell damage of one school ("Increases damage done by Fire spells"): each its own stat - a spec counts the schools it casts
local SCHOOL = { ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "ARCANE", ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "FIRE",
  ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "FROST", ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "HOLY",
  ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "NATURE", ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "SHADOW" }
G.SCHOOLS = { "ARCANE", "FIRE", "FROST", "HOLY", "NATURE", "SHADOW" }
-- WoW Forever's gear hit, crit, expertise, dodge, parry and block chance are flat "+X%" effects. When
-- the game reports them as rating it is at the level-60 rate (WoWSims Forever's numbers):
-- 10 hit, 14 crit, 10 expertise, 12 dodge, 15 parry, 5 block a 1%. Questicus weighs them per 1%, so a
-- rating-sized number is turned into percent; haste is weighed per point of rating (a small "+1%" is
-- turned into rating the other way, at 10 a 1%).
G.PCT = { HIT = 10, CRIT = 14, EXP = 10, DODGE = 12, PARRY = 15, BLOCKPCT = 5 }
local HASTE_PER_PCT = 10
-- up to this a number is taken as percent, above it as rating. (Some gear has a few points of hit: 5 rating is half a percent - it was
-- counted as 5%, as much as four good items. Nothing gives 4% hit or expertise in one piece)
local AS_PCT = { HIT = 3, EXP = 3, BLOCKPCT = 4 }
-- the few pieces with only 2 or 3 points of hit rating, by id (Vigorsteel Vambraces, Bindings of Elements, Shadowcraft Spaulders and
-- Boots, Pale Moon Cloak): too small to tell from percent
local FEW_HIT = { [13951] = 3, [16671] = 3, [16708] = 2, [16711] = 3, [18734] = 3 }
-- an item's stats in Questicus' terms: { STR = 5, CRIT = 1 (%), HASTE = 16 (rating), ... }
local function norm(st)
  local out = {}
  if type(st) ~= "table" then return out end
  for k, keys in pairs(S) do
    local v = 0
    if type(keys) == "table" then
      for _, key in ipairs(keys) do v = v + (tonumber(st[key]) or 0) end
    else
      v = tonumber(st[keys]) or 0
    end
    if v ~= 0 then
      local rate = G.PCT[k]
      if rate and v > (AS_PCT[k] or 5) then v = math.floor(v / rate * 100 + 0.5) / 100 end
      if k == "HASTE" and v <= 5 then v = v * HASTE_PER_PCT end
      out[k] = v
    end
  end
  for key, school in pairs(SCHOOL) do
    local v = tonumber(st[key]) or 0
    if v ~= 0 then out[school] = v end
  end
  return out
end
G.NormStats = norm

-- the weights: Weights.lua (per class, role and level). W only names the roles there are, with something to fall back
-- on for a class / role that table doesn't have
local GW = Q.GearWeights
local W = {
  melee = GW.AT60.WARRIOR.melee, agile = GW.AT60.ROGUE.agile, ranged = GW.AT60.HUNTER.ranged,
  caster = GW.AT60.MAGE.caster, heal = GW.AT60.PRIEST.heal, tank = GW.AT60.WARRIOR.tank,
}
G.WEIGHTS = W
-- two weapons in hand (an off-hand weapon, not a shield or a held item)
local function dualWield()
  local l = GetInventoryItemLink and GetInventoryItemLink("player", 17)
  local loc = l and select(9, Q.GetItemInfo(l))
  return loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND"
end
G.DualWield = dualWield
-- a score or a gain as text: 34.7, 512; +8.6 with sign
function G.Num(v, sign)
  return (sign and (v >= 0 and "+" or "-") or v < 0 and "-" or "") .. (math.abs(v) >= 100 and "%d" or "%.1f"):format(math.abs(v) >= 100 and math.floor(math.abs(v) + 0.5) or math.abs(v))
end
-- the default weights of a role for you, now; and where they come from ("sim", "run", "est")
local function base(role)
  local pl = Q.player or {}
  local w, src = GW.For(pl.class, role, pl.level, dualWield())
  if w then return w, src end
  local cls = ({ melee = "WARRIOR", agile = "ROGUE", ranged = "HUNTER", caster = "MAGE", heal = "PRIEST", tank = "WARRIOR" })[role]
  return GW.For(cls or "WARRIOR", cls and role or "melee", pl.level, false), "est"
end
G.BaseWeights = base
G.STAT_NAMES = { STR = "Strength", AGI = "Agility", STA = "Stamina", INT = "Intellect", SPI = "Spirit", ARMOR = "Armor",
  AP = L["Attack power"], RAP = L["Ranged attack power"], FAP = "Feral attack power", SP = L["Spell power"],
  SDMG = "Spell damage", ARCANE = "Arcane damage", FIRE = "Fire damage", FROST = "Frost damage", HOLY = "Holy damage",
  NATURE = "Nature damage", SHADOW = "Shadow damage", HEAL = "Healing", SPEN = "Spell penetration",
  CRIT = "Crit", HIT = "Hit", HASTE = "Haste", EXP = "Expertise",
  MP5 = L["Mana per 5"], HP5 = "Health per 5", DEF = "Defense", DODGE = "Dodge", PARRY = "Parry",
  BLOCKPCT = "Block chance", BLOCK = "Block", DPS = L["Weapon damage"],
  RDPS = "Ranged weapon damage", WDPS = "Wand damage", ODPS = "Off-hand damage" }
G.STAT_ORDER = { "STR", "AGI", "STA", "INT", "SPI", "AP", "RAP", "SDMG", "HEAL", "CRIT", "HIT", "HASTE", "EXP",
  "MP5", "HP5", "SPEN", "ARMOR", "DEF", "DODGE", "PARRY", "BLOCKPCT", "BLOCK", "DPS" }
-- (shown with a % in the explanations)
G.PCT_STATS = { CRIT = true, HIT = true, EXP = true, DODGE = true, PARRY = true, BLOCKPCT = true }
G.WEAPON_NAMES = { [0] = "One-hand axes", [1] = "Two-hand axes", [2] = "Bows", [3] = "Guns", [4] = "One-hand maces",
  [5] = L["Two-hand maces"], [6] = "Polearms", [7] = L["One-hand swords"], [8] = L["Two-hand swords"], [10] = "Staves",
  [13] = "Fist weapons", [15] = "Daggers", [16] = "Thrown", [18] = "Crossbows", [19] = "Wands" }
G.ARMOR_NAMES = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shields" }

-- what you told Questicus about gear (survey: stat priority + weapon types; "not for me" answers)
local function learned()
  Q.char.gear = Q.char.gear or { deny = {}, armor = {}, weapon = {}, stat = {} }
  return Q.char.gear
end
G.Learned = learned

-- weights you set yourself (Options > Stat weights), per character and role: used as they are
local function custom(role)
  local g = learned()
  g.custom = type(g.custom) == "table" and g.custom or {}
  if role then
    local c = g.custom[role]
    if type(c) == "table" and next(c) then return c end
    return nil
  end
  return g.custom
end
G.CustomWeights = custom
-- up to 0.9.050 changing one number saved the whole table: every saved number that is still that version's default goes,
-- so it follows your level like the rest (once per character)
local OLD = {
  melee = { STR = 2.0, AGI = 1.0, STA = 0.7, INT = 0.25, AP = 0.9, CRIT = 16, HIT = 16, HASTE = 0.5, EXP = 5, HP5 = 0.3, DPS = 9, ARMOR = 0.012 },
  agile = { AGI = 2.0, STR = 1.0, STA = 0.7, AP = 0.9, FAP = 0.9, CRIT = 16, HIT = 16, HASTE = 0.6, EXP = 5, HP5 = 0.3, DPS = 8, ARMOR = 0.012 },
  ranged = { AGI = 2.2, STA = 0.7, INT = 0.5, AP = 0.5, RAP = 0.9, CRIT = 16, HIT = 16, HASTE = 0.5, HP5 = 0.2, DPS = 1.5, RDPS = 9, ARMOR = 0.01 },
  caster = { INT = 1.0, SPI = 0.7, STA = 0.8, SP = 1.2, SDMG = 1.2, SCHOOL = 1.0, SPEN = 0.3, CRIT = 9, HIT = 9, HASTE = 0.5, MP5 = 1.5, WDPS = 4, ARMOR = 0.005 },
  heal = { INT = 1.0, SPI = 1.0, STA = 0.5, SP = 0.6, HEAL = 0.8, HASTE = 0.3, MP5 = 2.0, ARMOR = 0.005 },
  tank = { STA = 1.6, AGI = 1.0, STR = 1.0, FAP = 0.3, ARMOR = 0.05, DEF = 2.0, DODGE = 14, PARRY = 13.5, BLOCKPCT = 3, BLOCK = 0.5, EXP = 4, HP5 = 0.6, HASTE = 0.1, DPS = 4 },
}
function G.MigrateWeights()
  local g = learned()
  -- (one number for "school spell damage" up to 0.9.050: now each school has its own)
  local function split(t, role)
    if type(t) ~= "table" or t.SCHOOL == nil then return end
    for _, k in ipairs(G.SCHOOLS) do if (base(role)[k] or 0) > 0 and t[k] == nil then t[k] = t.SCHOOL end end
    t.SCHOOL = nil
  end
  for role, c in pairs(custom()) do split(c, role) end
  split(g.stat, G:Role())
  if g.weightsV == 2 then return end
  g.weightsV = 2
  for role, c in pairs(custom()) do
    if type(c) == "table" then
      for k, v in pairs(c) do
        local d = OLD[role] and OLD[role][k]
        if d and type(v) == "number" and math.abs(v - d) < 1e-6 then c[k] = nil end
      end
      if not next(c) then g.custom[role] = nil end
    end
  end
end
Q:On("QC_READY", function() G.MigrateWeights(); G:Reset() end)
-- the stats a role has a weight for (the settings page lists these)
function G:RoleStats(role)
  local out, b = {}, base(role)
  for _, k in ipairs(G.STAT_ORDER) do out[#out + 1] = k end
  for _, k in ipairs({ "RDPS", "WDPS", "ODPS", "ARCANE", "FIRE", "FROST", "HOLY", "NATURE", "SHADOW" }) do if (b[k] or 0) > 0 and #out < 27 then out[#out + 1] = k end end
  return out
end
-- the default weight of a stat for a role (0 when the role doesn't count it)
function G.DefaultWeight(role, stat) return base(role)[stat] or 0 end
function G.SetWeight(role, stat, v)
  local all = custom()
  -- (only the numbers you change are kept: the rest go on following your level)
  all[role] = type(all[role]) == "table" and all[role] or {}
  all[role][stat] = math.max(0, tonumber(v) or 0)
  G:Changed()
end
function G.ResetWeights(role)
  custom()[role] = nil
  G:Changed()
end
-- weights changed: scores worked out again, the route's gear steps too
function G:Changed()
  G:Reset()
  if Q.Planner and Q.Planner.Replan then Q.Planner:Replan(1) end
end

-- a spec's stat priority (nil: none)
function G.StatPrio(role)
  local p = Q.prefs.statPrio
  if role ~= G:Role() then p = type(Q.prefs.statPrioBy) == "table" and Q.prefs.statPrioBy[role] or nil end
  if type(p) ~= "table" or #p == 0 then return nil end
  -- ("Spell power" could be picked before: the game's items have spell damage and healing instead)
  for i, k in ipairs(p) do
    if k == "SP" then
      local new, has = GW.Kind(Q.player.class, role):find("heal") and "HEAL" or "SDMG", false
      for _, o in ipairs(p) do if o == new then has = true end end
      if has then table.remove(p, i) else p[i] = new end
      break
    end
  end
  return #p > 0 and p or nil
end
-- "wrong stats for me" answers count for the spec you gave them as
local function turned(role)
  local g = learned()
  g.statBy = type(g.statBy) == "table" and g.statBy or {}
  role = GW.Spec(role)
  local t = g.statBy[role]
  -- (answers from before specs could be picked: for the choice made then)
  if not t and type(g.stat) == "table" and next(g.stat) and not GW.IsSpec(Q.player.class, role) then t = g.stat end
  return t or {}
end
-- the weights actually used: your own weights if you set them for this role; otherwise the role's,
-- then your stat priority (1st counts most), then what you said about items you turned down
-- ("bad stats for me" lowers those stats)
function G:Weights(role)
  local mine = custom(role)
  if mine then
    local w = {}
    for k, v in pairs(mine) do w[k] = v end
    if w.SP then
      local k = GW.Kind(Q.player.class, role):find("heal") and "HEAL" or "SDMG"
      if w[k] == nil then w[k] = w.SP end
    end
    -- (the stats you left alone: their default at your level)
    for k, v in pairs(base(role)) do if w[k] == nil then w[k] = v end end
    if mine.HIT and not mine.HITOVER then w.HITOVER = math.min(w.HITOVER or 0, w.HIT) end
    return w
  end
  local def = base(role)
  local w = {}
  for k, v in pairs(def) do w[k] = v end
  local prio = G.StatPrio(role)
  if prio then
    local top = 0
    for k, v in pairs(def) do
      if v < 5 and k ~= "WDPS" and k ~= "RDPS" and k ~= "ODPS" and k ~= "HASTE" and k ~= "HITOVER" and not G.PCT_STATS[k] then top = math.max(top, v) end
    end
    local inPrio = {}
    for i, k in ipairs(prio) do
      inPrio[k] = true
      local mult = ({ 1.6, 1.35, 1.15, 1.05, 1.0 })[i] or 1
      local v = w[k] or (top > 0 and top * 0.6) or 1
      if (k == "HASTE" or k == "SPEN") and not w[k] then v = top * 0.3 end
      if G.PCT_STATS[k] then v = w[k] or 12 end
      if k == "DPS" then v = w[k] or 6 end
      w[k] = v * mult
    end
    for k, v in pairs(w) do
      if not inPrio[k] and k ~= "DPS" and k ~= "RDPS" and k ~= "WDPS" and k ~= "ODPS" and k ~= "ARMOR" then w[k] = v * 0.8 end
    end
  end
  for k, f in pairs(turned(role)) do if w[k] then w[k] = w[k] * f end end
  return w
end

-- armor subclass the class can wear (1 cloth, 2 leather, 3 mail, 4 plate); mail/plate at 40
local ARMOR_MAX = { WARRIOR = { 3, 4 }, PALADIN = { 3, 4 }, HUNTER = { 2, 3 }, SHAMAN = { 2, 3 }, ROGUE = { 2, 2 },
  DRUID = { 2, 2 }, PRIEST = { 1, 1 }, MAGE = { 1, 1 }, WARLOCK = { 1, 1 } }
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local DUAL = { WARRIOR = 20, ROGUE = 10, HUNTER = 20 }
local RELIC = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
-- can you hold a weapon in each hand at this level? (trained already, or old enough by then)
local function dual(level)
  local from = DUAL[Q.player.class]
  if not from then return false end
  if IsPlayerSpell then local ok, v = pcall(IsPlayerSpell, 674); if ok and not Q.Secret(v) and v == true then return true end end
  return (level or Q.player.level or 1) >= from
end
G.CanDual = dual
-- weapon subclasses: 0 1H axe, 1 2H axe, 2 bow, 3 gun, 4 1H mace, 5 2H mace, 6 polearm, 7 1H sword, 8 2H sword,
-- 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand
-- (who can use what: the WoW Forever client's own weapon skills - rogues got one-handed axes, druids polearms. Not a hunter's thrown weapons:
-- he can learn them, but Auto Shot and his shots need a bow, gun or crossbow - bug job T-0045)
local WEAPONS = {
  WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }, PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
  HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 18 }, ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
  PRIEST = { 4, 10, 15, 19 }, SHAMAN = { 0, 1, 4, 5, 10, 13, 15 }, MAGE = { 7, 10, 15, 19 }, WARLOCK = { 7, 10, 15, 19 },
  DRUID = { 4, 5, 6, 10, 13, 15 },
}

local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
  INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
  INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
  INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
  INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
  INVTYPE_RELIC = { 18 },
}

-- (nothing chosen, or a choice that isn't one of this class's: what the class mostly levels as)
local FIRST = { WARRIOR = "melee", PALADIN = "melee", HUNTER = "ranged", ROGUE = "agile", PRIEST = "caster", SHAMAN = "melee",
  MAGE = "caster", WARLOCK = "caster", DRUID = "agile" }
function G:Role()
  local cls, role = Q.player.class, Q.prefs.role
  local mine = GW.AT60[cls]
  if role and (mine and mine[role] or not mine and W[role]) then return role end
  return FIRST[cls] or "melee"
end

-- ------------------------------------------------------------------ item info
local function itemInfo(item)
  local name, link, quality, ilvl, reqLevel, _, _, _, equipLoc, _, sell, classID, subID = Q.GetItemInfo(item)
  if not name then
    if C_Item and C_Item.RequestLoadItemDataByID and type(item) == "number" then
      pcall(C_Item.RequestLoadItemDataByID, item)
    end
    return nil
  end
  local id = type(item) == "number" and item or tonumber(tostring(link or item):match("item:(%d+)"))
  return { id = id, name = name, link = link, quality = quality, ilvl = ilvl, req = reqLevel or 0, loc = equipLoc,
    sell = sell or 0, class = classID, sub = subID }
end
G.ItemInfo = itemInfo

local function stats(link)
  local f = (C_Item and C_Item.GetItemStats) or GetItemStats
  if not f then return {} end
  local ok, t = pcall(f, link)
  local out = norm(ok and t or {})
  -- (the few with only 2 or 3 points of hit rating: known by their id)
  local few = out.HIT and FEW_HIT[tonumber(link) or tonumber(tostring(link):match("item:(%d+)")) or 0]
  if few and out.HIT == few then out.HIT = few / 10 end
  return out
end

-- reputation an item needs (ForeverDB item fields 13 / 14: faction, standing 0 Hated ... 7 Exalted)
G.STANDING = { [0] = "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
function G:RepNeed(id)
  local rec = id and D:Item(id)
  if rec and rec[13] and rec[13] > 0 then return rec[13], rec[14] or 0 end
end
function G:RepOK(id)
  local f, need = G:RepNeed(id)
  if not f then return true end
  local reaction
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local ok, fd = pcall(C_Reputation.GetFactionDataByID, f)
    reaction = ok and fd and fd.reaction or nil
  elseif GetFactionInfoByID then
    local ok, _, _, standing = pcall(GetFactionInfoByID, f)
    reaction = ok and standing or nil
  end
  if not reaction then return false end            -- you haven't met them yet
  return reaction - 1 >= need
end

-- can this character use the item (at `level`)? bare: by class and level alone, whatever you ticked or turned down
function G:CanUse(it, level, plan, bare)
  local cls = Q.player.class
  level = level or Q.player.level
  if not it.loc or it.loc == "" or it.loc == "INVTYPE_BODY" or it.loc == "INVTYPE_TABARD" or it.loc == "INVTYPE_BAG" then
    return false
  end
  if (it.req or 0) > level then return false end
  -- (made for other classes)
  local rec = it.id and D:Item(it.id)
  local mask = rec and tonumber(rec[9]) or 0
  if mask > 0 and Q.player.classID and not Q.HasBit(mask, Q.player.classID) then return false end
  if it.class == 4 and RELIC[it.sub] and RELIC[it.sub] ~= cls then return false end
  if not plan and not G:RepOK(it.id) then return false end
  local lg = learned()
  if not bare and it.class == 4 and it.sub and lg.armor[it.sub] then return false end      -- "wrong armor type for me"
  if not bare and it.class == 2 and it.sub then
    if lg.weapon[it.sub] then return false end                                 -- "wrong weapon type for me"
    local allowed = Q.prefs.weapons                                            -- survey: weapon types you use
    if type(allowed) == "table" and next(allowed) and not allowed[it.sub] then return false end
  end
  if it.class == 4 then -- armor
    if it.sub == 6 then return SHIELD[cls] or false end
    if it.sub and it.sub >= 1 and it.sub <= 4 then
      local m = ARMOR_MAX[cls] or { 1, 1 }
      return it.sub <= (level >= 40 and m[2] or m[1])
    end
    return true
  elseif it.class == 2 then
    for _, s in ipairs(WEAPONS[cls] or {}) do if s == it.sub then return true end end
    return false
  end
  return SLOTS[it.loc] ~= nil
end

-- ------------------------------------------------------------------ scoring
-- An item's score = each of its stats x that stat's weight, added up. Hit and expertise only count up to what still
-- helps you (GW.HitCap), so an item is scored knowing the hit and expertise on the gear that stays on.
local worn = {}                   -- [slot] = { link, stats, it }; what G:Reset forgets
local function wornIn(slot)
  local link = GetInventoryItemLink("player", slot)
  if not link then return nil end
  local e = worn[slot]
  if e and e.link == link then return e end
  local it = itemInfo(link)
  if not it then return nil end
  e = { link = link, it = it, st = stats(link) }
  worn[slot] = e
  return e
end
local GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
-- is all you wear known yet? (what the game never sends doesn't hold anything up for ever)
local unready, gaveUp                -- (gaveUp: scores were made without knowing something you wear)
function G.WornReady()
  for _, s in ipairs(GEAR_SLOTS) do
    if GetInventoryItemLink("player", s) and not wornIn(s) then
      local now = GetTime and GetTime() or 0
      unready = unready or now
      if now - unready > 20 then gaveUp = true return true end
      return false
    end
  end
  unready = nil
  return true
end
-- item sets (user 2026-12-23: "when doing the math set bonuses need to be accounted for"): a bonus counts like a piece of gear of
-- its own, on the side that has enough pieces for it
local GS = Q.GearSets
-- adds the bonuses a set gives with more than `from` and up to `to` pieces to a list for scoreOf
local function bonuses(list, sid, from, to)
  for _, b in ipairs(to > from and GS.SETS[sid][4] or {}) do
    if b[1] > from and b[1] <= to then
      b.e = b.e or { it = {}, st = b[2], set = sid, n = b[1], est = b[3] }
      list[#list + 1] = b.e
    end
  end
end
-- how many pieces of each set are in a list of { it, ... }: added to t
local function pieces(list, t)
  for _, e in ipairs(list) do
    local sid = GS.Of(e.it.id)
    if sid then t[sid] = (t[sid] or 0) + 1 end
  end
  return t
end
-- crit that is only for weapons or only for spells, for this spec
local SPELL, WEAPON = { caster = 1, heal = 1 }, { melee = 1, agile = 1, ranged = 1, tank = 1 }
local function critShare(k, role)
  local class, kind = Q.player.class, GW.Kind(Q.player.class, role)
  if kind == "melee" and (class == "PALADIN" or class == "SHAMAN") then return 0.5 end
  return (k == "SCRIT" and SPELL or WEAPON)[kind] or 0
end
-- what the gear that stays on has already: hit, expertise (in %), Defense, the stats that give mana, pieces of each set. without: the slots
-- that change. Worked out once per set of slots until your gear changes
local rests = {}
local function rest(without)
  local key = ""
  for _, s in ipairs(GEAR_SLOTS) do if without and without[s] then key = key .. s .. "," end end
  if rests[key] then return rests[key] end
  local r, list, all = { HIT = 0, EXP = 0, DEF = 0, INT = 0, SPI = 0, MP5 = 0, CRIT = 0, SCRIT = 0, REGEN = 0, sets = {} }, {}, true
  for _, s in ipairs(GEAR_SLOTS) do
    if not (without and without[s]) then
      local e = wornIn(s)
      if e then list[#list + 1] = e elseif GetInventoryItemLink("player", s) then all = false end
    end
  end
  pieces(list, r.sets)
  for sid, n in pairs(r.sets) do bonuses(list, sid, 0, n) end
  for _, e in ipairs(list) do for k, v in pairs(e.st) do if type(r[k]) == "number" then r[k] = r[k] + v end end end
  if all then rests[key] = r end
  return r
end
-- mana a healer has from the gear that stays on, over a boss fight (GW.MANA)
-- own: stats with a weight you set yourself, they don't count towards the goal
local function manaOf(ctx, m, own)
  local v = 0
  for k in pairs(m.drop) do if not (own and own[k]) then v = v + (ctx[k] or 0) * m[k] end end
  return v + (m.CRIT or 0) * (ctx.SCRIT or 0)
end
-- the two sides of a change: what goes off and what comes on, each with the set bonuses only that side has
local function sides(newList, oldList, ctx)
  local a, b = pieces(newList, {}), pieces(oldList, {})
  for sid, n in pairs(a) do bonuses(newList, sid, ctx.sets[sid] or 0, (ctx.sets[sid] or 0) + n) end
  for sid, n in pairs(b) do bonuses(oldList, sid, ctx.sets[sid] or 0, (ctx.sets[sid] or 0) + n) end
end
-- a lighter armor type than you could wear counts a little less
function G.ArmorFactor(it, level, class)
  if it.class == 4 and it.sub and it.sub >= 1 and it.sub <= 4 and it.loc ~= "INVTYPE_CLOAK" then
    local m = ARMOR_MAX[class or Q.player.class] or { 1, 1 }
    if it.sub < ((level or Q.player.level) >= 40 and m[2] or m[1]) then return 0.9 end
  end
  return 1
end
-- score of a list of { it, st, off = in the off hand }; ctx = rest(); why = a table that gets [stat] = { v, pts, w, cut }
-- and why.light = points lost to a lighter armor type. A set bonus is one line of its own: why["SET:<set>:<pieces>"]
local function scoreOf(list, role, w, ctx, why)
  local level, class = Q.player.level, Q.player.class
  local hit, exp = ctx.HIT, ctx.EXP
  local hitCap, expCap = GW.HitCap(class, role, level), GW.ExpCap(level, role)
  local def, defCap = ctx.DEF or 0, GW.DefCap(class, role, level)
  local mana = GW.Mana(class, role, level)
  local own = mana and custom(role) or nil
  local have = mana and manaOf(ctx, mana, own) or 0
  local total = 0
  for _, e in ipairs(list) do
    local it, sum, whole = e.it, 0, 0                   -- (whole: what a lighter armor type doesn't make less - hit, expertise, Defense)
    local got = {}
    local function tally(key, v, wt, cut)
      local pts = v * wt
      if key == "HIT" or key == "EXP" or key == "DEF" then whole = whole + pts else sum = sum + pts end
      if why then got[#got + 1] = { key, v, pts, wt, cut } end
    end
    for k, v in pairs(e.st) do
      if k == "DPS" then
        local ranged = it.loc == "INVTYPE_RANGED" or it.loc == "INVTYPE_RANGEDRIGHT" or it.loc == "INVTYPE_THROWN"
        local wand = it.class == 2 and it.sub == 19
        if wand then tally("WDPS", v, w.WDPS or 0)
        elseif ranged then tally("RDPS", v, w.RDPS or 0)
        elseif e.off then tally("ODPS", v, w.ODPS or (w.DPS or 0) * 0.3)
        else tally("DPS", v, w.DPS or 0) end
      elseif k == "HIT" then
        local inside = math.max(0, math.min(v, hitCap - hit))
        hit = hit + v
        local wt = w.HIT or 0
        local pts = inside * wt + (v - inside) * (w.HITOVER or 0)
        tally("HIT", v, v ~= 0 and pts / v or wt, inside < v and (w.HITOVER or 0) < wt)
      elseif k == "EXP" then
        local inside = math.max(0, math.min(v, expCap - exp))
        exp = exp + v
        tally("EXP", v, v ~= 0 and inside * (w.EXP or 0) / v or 0, inside < v and (w.EXP or 0) > 0)
      elseif k == "DEF" and defCap and w.DEFOVER then
        local inside = math.max(0, math.min(v, defCap - def))
        def = def + v
        local over = math.min(w.DEFOVER, w.DEF or 0)
        tally("DEF", v, v ~= 0 and (inside * (w.DEF or 0) + (v - inside) * over) / v or 0, inside < v and over < (w.DEF or 0))
      elseif k == "MCRIT" or k == "SCRIT" then tally(k, v, (w.CRIT or 0) * critShare(k, role))
      elseif mana and mana.drop[k] and v > 0 and not (own and own[k]) then
        -- (mana past what carries you through a boss fight is worth little; a weight you set yourself stays as it is)
        local got1 = v * mana[k]
        local inside = math.max(0, math.min(got1, mana.goal - have))
        have = have + got1
        local cut = own and own[k] and 0 or (1 - inside / got1) * mana.drop[k]
        -- (what is cut is cut in full, whatever the armor type)
        local lost = v * (w[k] or 0) * cut
        sum, whole = sum + lost, whole - lost
        tally(k, v, (w[k] or 0) * (1 - cut), cut > 0.01)
      else
        tally(k, v, w[k] or 0)
      end
    end
    -- wearing a lighter armor type than you could: small penalty (you will outgrow it)
    local f = G.ArmorFactor(it, level, class)
    total = total + sum * f + whole
    if why and e.set then
      why["SET:" .. e.set .. ":" .. e.n] = { v = e.n, pts = sum + whole, w = (sum + whole) / e.n, set = e.set, est = e.est }
    elseif why then
      for _, g in ipairs(got) do
        local r = why[g[1]] or { v = 0, pts = 0, w = g[4] }
        r.v, r.pts, r.w, r.cut = r.v + g[2], r.pts + g[3], g[4], r.cut or g[5]
        why[g[1]] = r
      end
      if f < 1 then why.light = (why.light or 0) + sum * (f - 1) end
    end
  end
  return total
end

function G:Score(link, role)
  local it = itemInfo(link)
  if not it then return nil end
  role = role or G:Role()
  return scoreOf({ { it = it, st = stats(it.link) } }, role, G:Weights(role), rest(SLOTS[it.loc] and { [SLOTS[it.loc][1]] = true })), it
end

-- what you wear in a slot, as it counts there (a weapon in the off hand counts less); nil: nothing there or loading
function G.WornScore(inv, role)
  local e = wornIn(inv)
  if not e then return nil end
  role = role or G:Role()
  local list, ctx = { { it = e.it, st = e.st, off = inv == 17 } }, rest({ [inv] = true })
  sides({}, list, ctx)
  return scoreOf(list, role, G:Weights(role), ctx)
end

-- what everything you wear is worth together (for "your whole gear"); nil while something is still loading
local wornTotal
local totalWorn
function G.TotalWorn(...) return totalWorn(...) end
function totalWorn(role, w)
  if wornTotal and wornTotal[role] then return wornTotal[role] end
  local list = {}
  for _, s in ipairs(GEAR_SLOTS) do
    local e = wornIn(s)
    if not e and GetInventoryItemLink("player", s) then return nil end
    if e then list[#list + 1] = { it = e.it, st = e.st, off = s == 17 } end
  end
  for sid, n in pairs(pieces(list, {})) do bonuses(list, sid, 0, n) end
  wornTotal = wornTotal or {}
  wornTotal[role] = scoreOf(list, role, w, { HIT = 0, EXP = 0 })
  return wornTotal[role]
end

-- how an item compares with what you wear: { new, old, gain, pct, slot, replaced (link), it, role, w, empty,
-- whyNew, whyOld (with `explain`), whole }. nil = still loading; false = not for you
-- forRole: another role than yours (the gear guide's button); plan: something to work towards - also what still needs a
-- standing with a faction, or what you turned down
-- item: an id or link, or { it, st } - an item with its stats known already (GearLevel.lua)
-- hand: only for this hand (16 or 17)
local function compare(item, level, explain, forRole, plan, hand)
  local known = type(item) == "table" and item or nil
  local it
  if known then it, item = known.it, known.it.id else it = itemInfo(item) end
  if not it then return nil end                  -- not cached yet
  local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
  if id and learned().deny[id] and not plan then return false end   -- you said it's not for you
  if not G:CanUse(it, level, plan) then return false end
  local slots = SLOTS[it.loc]
  if not slots then return false end
  if it.loc == "INVTYPE_WEAPON" and not dual(level) then slots = { 16 } end
  if it.loc == "INVTYPE_WEAPONOFFHAND" and not dual(level) then return false end
  if hand and slots[1] == 16 or hand and slots[1] == 17 then
    local fits
    for _, s in ipairs(slots) do fits = fits or s == hand end
    if not fits then return false end
    slots = { hand }
  end
  local role = forRole or G:Role()
  local w = G:Weights(role)
  local st = known and known.st or stats(it.link)
  -- the ways to put it on: each { slot, the slots it empties }
  local ways = {}
  local mh = wornIn(16)
  if it.loc == "INVTYPE_2HWEAPON" then
    ways[1] = { 16, { [16] = true, [17] = true } }
  elseif mh and mh.it.loc == "INVTYPE_2HWEAPON" and (slots[1] == 16 or slots[1] == 17 or slots[2] == 17) then
    -- a two-hander in the main hand: a one-hander, shield or off-hand item means taking it off, so it has
    -- to beat the whole two-hander (the empty off-hand slot made every one of them a "+100%" upgrade)
    ways[1] = { slots[1], { [16] = true, [17] = true } }
  else
    for _, s in ipairs(slots) do ways[#ways + 1] = { s, { [s] = true } } end
  end
  local best
  for _, way in ipairs(ways) do
    local slot, out = way[1], way[2]
    local ctx = rest(out)
    local oldList = {}
    for _, s in ipairs(GEAR_SLOTS) do
      local e = out[s] and wornIn(s)
      -- (a thrown weapon does nothing for a hunter: whatever he can shoot with is better)
      if e and not (e.it.class == 2 and e.it.sub == 16 and Q.player.class == "HUNTER") then oldList[#oldList + 1] = { it = e.it, st = e.st, off = s == 17 } end
      if out[s] and not e and GetInventoryItemLink("player", s) then return nil end   -- (what you wear is loading)
    end
    local newList = { { it = it, st = st, off = slot == 17 } }
    local nOld = #oldList
    sides(newList, oldList, ctx)
    local new, old = scoreOf(newList, role, w, ctx), scoreOf(oldList, role, w, ctx)
    if not best or new - old > best.gain then
      local r = wornIn(slot) or wornIn(16)
      best = { new = new, old = old, gain = new - old, slot = slot, it = it, role = role, w = w, out = out,
        replaced = nOld > 0 and ((out[slot] and wornIn(slot) or r) or {}).link or nil, empty = nOld == 0,
        newList = newList, oldList = oldList, ctx = ctx }
    end
  end
  if not best then return false end
  -- (what you wear there may score nothing at all - a trinket with only a "Use:" effect: no percentage to work out)
  best.zero = not best.empty and best.old <= 0 and best.new > 0
  best.pct = best.old > 0 and best.gain / best.old * 100 or (best.gain > 0 and 100 or 0)
  if explain then
    best.whyNew, best.whyOld = {}, {}
    scoreOf(best.newList, role, w, best.ctx, best.whyNew)
    scoreOf(best.oldList, role, w, best.ctx, best.whyOld)
    local all = totalWorn(role, w)
    if all and all > 0 then best.whole = best.gain / all * 100 end
  end
  return best
end
G.Compare = compare
-- (for GearPlan.lua)
G.Inner = { stats = stats, wornIn = wornIn, custom = custom, critShare = critShare, slots = GEAR_SLOTS }

-- the hand you hold this in: 16, 17, nil
function G.HandOf(id, link)
  for _, s in ipairs({ 16, 17 }) do
    local e = wornIn(s)
    if e and e.it.id == id and (not link or G.SameSuffix(e.it.link, link)) then return s end
  end
end
-- (the same item: its id and its random suffix - "of the Bear" and "of the Tiger" share one id)
local function suffixOf(link)
  -- (this client: one of the link's bonus ids; the old field of its own is empty)
  local b = Q.GearLevel and Q.GearLevel.SuffixOf and Q.GearLevel.SuffixOf(link)
  if b then return b end
  local s = tostring(link or ""):match("item:%d*:[^:|]*:[^:|]*:[^:|]*:[^:|]*:[^:|]*:(%-?%d*)")
  return tonumber(s) or 0
end
function G.SameSuffix(a, b) return suffixOf(a) == suffixOf(b) end
function G.IsWornID(id)
  for _, s in ipairs(GEAR_SLOTS) do
    local e = wornIn(s)
    if e and e.it.id == id then return true end
  end
  return false
end
function G.IsWorn(id, link)
  for _, s in ipairs(GEAR_SLOTS) do
    local e = id and wornIn(s)
    if e and e.it.id == id and suffixOf(e.it.link) == suffixOf(link) then return true end
  end
  return false
end

-- where your gear stands against what your spec needs at 60 (user 2026-12-23: "caps must be met when gearing at 60"): { key, have, goal,
-- pct = shown with a % }, ... ; nil below 60 or while something you wear loads
function G.Targets(role)
  local class, level = Q.player.class, Q.player.level or 1
  if level < GW.TOP_LEVEL or not G.WornReady() then return nil end
  role = role or G:Role()
  local all, out, w = rest(), {}, G:Weights(role)
  local hit, def, mana = GW.HitCap(class, role, level), GW.DefCap(class, role, level), GW.Mana(class, role, level)
  -- (past 8% only a rogue's or two weapons' white swings go on gaining: the goal is where every ability lands)
  if (w.HIT or 0) > 0 and hit > 0 then out[#out + 1] = { key = "HIT", have = all.HIT, goal = class == "ROGUE" and 8 - (27 - hit) or hit, pct = true } end
  if (w.EXP or 0) > 0 then out[#out + 1] = { key = "EXP", have = all.EXP, goal = GW.ExpCap(level), pct = true } end
  if def then out[#out + 1] = { key = "DEF", have = all.DEF, goal = def } end
  if mana then out[#out + 1] = { key = "MANA", have = math.floor(manaOf(all, mana) / 10 + 0.5) * 10, goal = mana.goal } end
  return out
end
G.TARGET_TIP = {
  HIT = "Up to here every bit of hit from gear counts: your spells or abilities stop missing a raid boss. What your talents give is taken off already. For damage dealers hit counts 40% extra until then.",
  EXP = "Up to here expertise counts: past it a raid boss no longer dodges you.",
  DEF = "With this much Defense from gear (and 5 points in Anticipation) a raid boss can't land critical hits on you.",
  MANA = "Mana your gear gives over a boss fight of 5 minutes while you keep casting: Intellect, Spirit, mana per 5 seconds and what your crits give back. Below the goal mana counts as much as bigger heals; past it, healing and crit count more.",
}

-- Upgrade check: returns gain (score points), percent, slot, the item it replaces
function G:Upgrade(item, level)
  local c = compare(item, level)
  if c == nil then return nil end                -- not cached yet
  if not c or c.gain <= 0 then return 0 end
  return c.gain, c.pct, c.slot, c.replaced, c.it
end

-- ------------------------------------------------------------------ quest rewards
local qcache, qver = {}, nil
-- (ver: whoever keeps scores of their own - GearLevel.lua - sees that they're old)
G.ver = 0
-- (loaded: only that the game sent an item: scores that were complete still are - and it sends hundreds of them)
function G:Reset(loaded)
  wipe(qcache); wipe(worn); wipe(rests); wornTotal = nil
  if not loaded or gaveUp then G.ver, gaveUp, unready = G.ver + 1, nil, nil end
end
-- the quest's reward items: what the game showed (QS.Rewards: quest windows / recordings) wins over the
-- database's item -> quest list, which only fills quests nobody has opened yet
local function rewardItems(qid)
  local r = Q.Quests and Q.Quests.Rewards and Q.Quests.Rewards(qid)
  if r and (r[3] or r[4]) then
    local out = {}
    for _, i in ipairs(r[3] or {}) do out[#out + 1] = i end
    for _, i in ipairs(r[4] or {}) do out[#out + 1] = i end
    return out
  end
  return D.rewards and D.rewards[qid]
end

-- best upgrade among a quest's rewards: { item, pct } or false; nil while item data loads
function G:QuestUpgrade(qid)
  local ver = Q.Record and Q.Record.ver
  if ver ~= qver then wipe(qcache); qver = ver end
  local c = qcache[qid]
  if c ~= nil then return c end
  local items = rewardItems(qid)
  if not items then qcache[qid] = false; return false end
  local best, pending = false, false
  local lv = math.max(Q.player.level, (D:Quest(qid) or {})[3] or 1)
  for _, item in ipairs(items) do
    local gain, pct = G:Upgrade(item, lv)
    if gain == nil then pending = true
    -- (the most points, not the biggest percentage: +40% on a weak ring can do less for you than +10% on a weapon)
    elseif gain > 0 and (not best or gain > best.gain) then best = { item = item, pct = pct, gain = gain } end
  end
  if pending and not best then return nil end
  qcache[qid] = best
  return best
end

-- index of the reward to take in the quest frame (GetQuestReward)
function G:BestChoice()
  local n = GetNumQuestChoices and GetNumQuestChoices() or 0
  if n <= 1 then return n == 1 and 1 or nil end
  local bestI, bestPct, bestGain, sellI, sellV, loading = nil, 0, 0, 1, -1, false
  for i = 1, n do
    local link = GetQuestItemLink("choice", i)
    if link then
      local gain, pct = G:Upgrade(link)
      if gain == nil then loading = true end
      if gain and gain > 0 and gain > bestGain then bestI, bestPct, bestGain = i, pct, gain end
      local it = itemInfo(link)
      if it and it.sell > sellV then sellI, sellV = i, it.sell end
    else loading = true end                       -- (the game doesn't have this reward yet)
  end
  -- (something still loading: no advice yet rather than a wrong one - Auto.lua asks again)
  if loading then return nil, false, 0, true end
  return bestI or sellI, bestI ~= nil, bestPct, false, bestI and bestGain or nil
end

-- what class training at a level costs (copper): what your class trainer listed last time, else
-- the usual classic amount (about 3 spells of 6 x level^2 copper each)
function G.TrainingCost(level)
  local t = Q.char and Q.char.trainCost
  if t and t[level] ~= nil then return t[level] end
  if t and Q.char.trainCostAt and level <= (Q.char.trainCostAt or 0) then return 0 end
  -- the trainer listed this level and showed nothing for it: nothing to learn then
  if t and next(t) then
    local top = 0
    for l in pairs(t) do if l > top then top = l end end
    if level < top then return 0 end
  end
  -- every class's training costs, recorded by players at their trainers (ForeverDB train)
  local all = D.db and D.db.train and D.db.train[Q.player.class]
  if all and next(all) then
    G.trainByLevel = G.trainByLevel or {}
    local by = G.trainByLevel[Q.player.class]
    if not by then
      by = {}
      for _, e in pairs(all) do
        local cost, lv = tonumber(e[1]), tonumber(e[2])
        if cost and lv then by[lv] = (by[lv] or 0) + cost end
      end
      G.trainByLevel[Q.player.class] = by
    end
    return by[level] or 0
  end
  return 18 * level * level
end
-- what an item costs at a vendor: recorded prices (Questicus, Command Center), else 4 x its sell price
-- what a vendor asks for an item, as recorded in game (yours, then everyone's through ForeverDB)
function G.VendorRow(item, npc)
  local own = QuesticusCollect and QuesticusCollect.vendx and QuesticusCollect.vendx[npc]
  local row = own and own.i and own.i[item]
  if row then return row end
  local shared = D.db and D.db.vendx and D.db.vendx[npc]
  return shared and shared[item]
end
-- the price somebody saw at this vendor (nil: nobody did)
function G.KnownPrice(item, npc)
  local row = G.VendorRow(item, npc)
  if row and tonumber(row.p) then return tonumber(row.p) end
  for _, src in ipairs({ QuesticusCollect, CommandCenterCollect }) do
    local v = type(src) == "table" and src.vend and src.vend[npc]
    local e = v and v[item]
    if type(e) == "table" and tonumber(e[1]) then return tonumber(e[1]) end
  end
end
function G.BuyPrice(item, npc, it) return G.KnownPrice(item, npc) or (it and it.sell or 0) * 4 end

-- vendor upgrades near a point: list of { item, npc, pct, point }
--  * white (and grey) items only when they're weapons
--  * only when you can buy it and still pay for your next level's class training
function G:VendorUpgrades(level, near, radius)
  local out = {}
  if not D.db.vend then return out end
  local all = D:VendorTable()
  radius = radius or 400
  local money = GetMoney and GetMoney() or 0
  local keep = G.TrainingCost(level + 1)
  for item, npcs in pairs(all) do
    local rec = D:Item(item)
    local req = rec and rec[3] or 0
    if req <= level and req >= level - 6 and (rec and (rec[2] or 1) >= 1) then
      local enemy = Q.player.faction == "A" and "H" or "A"
      for _, npc in ipairs(npcs) do
        -- (not the other faction's vendors)
        local pts = D:Faction(npc) ~= enemy and D:Points("c" .. npc) or {}
        local p, d = D.Nearest(near, pts)
        if p and d <= radius then
          local gain, pct, _, _, it = G:Upgrade(item, level)
          local plain = it and (it.quality or (rec and rec[2]) or 1) <= 1 and it.class ~= 2
          -- can't buy it (reputation, tokens, ...): the vendor said so when it was recorded
          local row = G.VendorRow(item, npc)
          local blocked = row and (row.u == false or row.c ~= nil)
          -- (nobody has seen his price, and it is something good, or known to cost honor or Reals: not for gold)
          if not blocked and it then
            local FM, GG = Q.Farm, Q.GearGuide
            if FM and FM.COST and FM.COST[item] then blocked = true end
            for _, s in ipairs(GG and GG.Item and (GG.Item(item) or {}).src or {}) do if s[1] == "p" then blocked = true end end
            if not blocked and (it.quality or rec[2] or 1) >= 3 and not G.KnownPrice(item, npc) then blocked = true end
          end
          if gain and gain > 0 and pct >= 5 and it and not plain and not blocked
            and money - G.BuyPrice(item, npc, it) >= keep then
            out[#out + 1] = { item = item, npc = npc, pct = pct, gain = gain, point = p }
          end
          break
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.pct > b.pct end)
  return out
end

Q:On("PLAYER_EQUIPMENT_CHANGED", function() G:Reset(); Q.Throttle("replan", 1, function() Q:Send("QC_REPLAN") end) end)
Q:On("GET_ITEM_INFO_RECEIVED", function()
  Q.Throttle("iteminfo", 1.5, function() G:Reset(true); Q:Send("QC_REPLAN") end)
end)
Q:On("PLAYER_LEVEL_UP", function() G:Reset() end)
Q:On("QC_PREFS_CHANGED", function() G:Reset() end)       -- (role, stat priority, weapon types: the setup questions)

-- ------------------------------------------------------------------ why this item / not for me
-- the breakdown of an item against what you wear: { rows = { { k, new, old, dv, w, pts, cut } } (most points first),
-- light = points for a lighter armor type, c = compare()'s table }; nil = loading, false = not for you
function G:Breakdown(item, level, role, plan, hand)
  local c = compare(item, level, true, role, plan, hand)
  if not c then return c end
  local rows, seen = {}, {}
  local function row(k)
    if seen[k] or k == "light" then return end
    seen[k] = true
    local n, o = c.whyNew[k], c.whyOld[k]
    local nv, ov, np, op = n and n.v or 0, o and o.v or 0, n and n.pts or 0, o and o.pts or 0
    rows[#rows + 1] = { k = k, new = nv, old = ov, dv = nv - ov, w = (n or o).w, pts = np - op, newPts = np, oldPts = op,
      cut = (n and n.cut) or (o and o.cut), set = (n or o).set, est = (n or o).est }
  end
  for k in pairs(c.whyNew) do row(k) end
  for k in pairs(c.whyOld) do row(k) end
  table.sort(rows, function(a, b)
    local x, y = math.abs(a.pts), math.abs(b.pts)
    if x ~= y then return x > y end
    return a.k < b.k
  end)
  return { rows = rows, light = (c.whyNew.light or 0) - (c.whyOld.light or 0), c = c }
end
-- a row's name: a stat, or "The Five Thunders (3)"
function G.RowName(k)
  local sid, n = tostring(k):match("^SET:(%d+):(%d+)$")
  if sid then return L("%s (%d pieces)", GS.Name(tonumber(sid)), tonumber(n)) end
  return L[G.STAT_NAMES[k] or k]
end
-- a stat's amount as text
function G.StatText(k, v, sign)
  if tostring(k):find("^SET:") then return v ~= 0 and (sign and (v > 0 and "+" or "-") or "") .. "1" or "-" end
  local n = (k == "DPS" or k == "RDPS" or k == "WDPS" or k == "ODPS") and ("%.1f"):format(v) or ("%g"):format(math.floor(v * 100 + 0.5) / 100)
  return (sign and v > 0 and "+" or "") .. n .. (G.PCT_STATS[k] and "%" or "")
end
local function num(v) return ("%.1f"):format(v) end
-- a gain as text: "+8.6 points"
function G.Points(v) return L("%s points", G.Num(v or 0, true)) end
G.SOURCE_TEXT = {
  pvp = "Weights: for PvP - Stamina, hit up to the cap against players, then what your spec does (class guides, an estimate)",
  sim = "Weights: WoWSims Forever at level 60, scaled to your level",
  guide = "Weights: class guides for level 60, scaled to your level",
  fight = "Weights: healing, and the mana to go on through a 5-minute boss fight (WoWSims Forever's formulas, class guides)",
  est = "Weights: an estimate from similar classes, scaled to your level",
}
function G.SourceText(role)
  if custom(role) then return L["Weights: your own (Options > Stat weights)"] end
  local _, src = base(role)
  return L[G.SOURCE_TEXT[src] or G.SOURCE_TEXT.est]
end
-- lines explaining an upgrade: the sum behind the percentage, which stats make it, how it fits your priority
-- (at your level, or at the item's when it's for later: the route plans upgrades for the level you'll have then)
function G.LevelFor(item)
  local it = itemInfo(item)
  return math.max(Q.player.level, it and it.req or 0)
end
function G:Explain(item)
  local out = {}
  local b = G:Breakdown(item, G.LevelFor(item))
  if b == nil then return out end
  if not b or b.c.gain <= 0 then
    local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
    if id and learned().deny[id] then out[#out + 1] = L["You turned it down: "] .. L[learned().deny[id]] end
    return out
  end
  local c = b.c
  if c.empty then
    out[#out + 1] = L("%s points for an empty slot", num(c.new))
  elseif c.zero then
    out[#out + 1] = L("%s points - what you wear there has no stats that count", num(c.new))
  else
    out[#out + 1] = L("%s over %s", G.Points(c.gain), c.replaced and Q.GetItemInfo(c.replaced) or L["nothing"])
      .. (" (%s > %s)"):format(num(c.old), num(c.new))
  end
  local shown, other = 0, b.light
  for _, r in ipairs(b.rows) do
    if math.abs(r.pts) >= 0.05 then
      if shown < 4 then
        shown = shown + 1
        if tostring(r.k):find("^SET:") then out[#out + 1] = ("%s: %+.1f"):format(G.RowName(r.k), r.pts)
        else out[#out + 1] = ("%s %s: %+.1f"):format(G.StatText(r.k, r.dv, true), G.RowName(r.k), r.pts) end
      else other = other + r.pts end
    end
  end
  if math.abs(other) >= 0.05 then out[#out + 1] = L("the rest: %+.1f", other) end
  local prio = G.StatPrio(G:Role())
  if prio and b.rows[1] then
    for i, k in ipairs(prio) do
      if k == b.rows[1].k then out[#out + 1] = L("Matches your stat priority: %s is your #%d", L[G.STAT_NAMES[k] or k], i) end
    end
  end
  return out
end

G.DENY_REASONS = {
  { "type", "Wrong armor / weapon type for me" },
  { "stats", "Wrong stats for me" },
  { "keep", "I'm keeping what I have" },
  { "trip", "Not worth going for" },
}
-- turn an item down; Questicus learns from why
function G:Deny(item, reason)
  local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
  if not id then return end
  local lg = learned()
  local label
  for _, r in ipairs(G.DENY_REASONS) do if r[1] == reason then label = r[2] end end
  lg.deny[id] = label or reason
  local it = itemInfo(id)
  if it and reason == "type" then
    if it.class == 4 and it.sub then lg.armor[it.sub] = true end
    if it.class == 2 and it.sub then lg.weapon[it.sub] = true end
  elseif it and reason == "stats" then
    -- the two stats that made it look good count less from now on
    local w = G:Weights(G:Role())
    local st = stats(it.link)
    local parts = {}
    for k, v in pairs(st) do
      if (w[k] or 0) > 0 and k ~= "DPS" and k ~= "ARMOR" then parts[#parts + 1] = { k = k, s = v * w[k] } end
    end
    table.sort(parts, function(a, b) return a.s > b.s end)
    local t = {}
    for a, f in pairs(turned(G:Role())) do t[a] = f end
    for i = 1, math.min(2, #parts) do
      local k = parts[i].k
      t[k] = math.max(0.3, (t[k] or 1) * 0.7)
    end
    lg.statBy[G:Role()] = t
  end
  G:Reset()
  Q:Send("QC_REPLAN")
  return lg.deny[id]
end
Q:Command("gear", "gear you turned down (/qc gear reset forgets them)", function(arg)
  local lg = learned()
  if arg == "reset" then
    -- (only your gear answers: the stat weights you set yourself - Options > Stat weights - stay)
    local custom = Q.char.gear and Q.char.gear.custom
    Q.char.gear = nil
    if custom then learned(); Q.char.gear.custom, Q.char.gear.weightsV = custom, 2 end
    G:Reset(); Q:Send("QC_REPLAN")
    Q:Print(L["gear answers forgotten"])
    return
  end
  local n = 0
  for id, why in pairs(lg.deny) do n = n + 1; Q:Print((Q.GetItemInfo(id) or ("item " .. id)) .. ": " .. L[why]) end
  for sub in pairs(lg.armor) do Q:Print(L["never: "] .. (G.ARMOR_NAMES[sub] and L[G.ARMOR_NAMES[sub]] or sub)) end
  for sub in pairs(lg.weapon) do Q:Print(L["never: "] .. (G.WEAPON_NAMES[sub] and L[G.WEAPON_NAMES[sub]] or sub)) end
  for k, f in pairs(turned(G:Role())) do Q:Print(L("%s counts x%.2f", L[G.STAT_NAMES[k] or k], f)) end
  if n == 0 and not next(lg.armor) and not next(lg.weapon) then Q:Print(L["nothing turned down yet"]) end
end)
function G.ClassWeapons() return WEAPONS[Q.player.class] or {} end
-- (ticked before hunters lost that box: it would count as a choice nobody can see or take back)
Q:On("QC_READY", function()
  local w = Q.prefs and Q.prefs.weapons
  if Q.player.class == "HUNTER" and type(w) == "table" and w[16] then w[16] = nil; if not next(w) then Q.prefs.weapons = nil end end
end)
