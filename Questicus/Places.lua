-- Places and people somebody needs, and the way there with EverArrow (user 2026-12-30: "everywhere everarrow and eyekneed can be used it should be"):
-- an anvil, a forge, a cooking fire or a moonwell for a craft, your class trainer, a riding trainer, the first trainer of a profession, an auction house.
local Q = Questicus
local L = Q.L
local D = Q.Data
local PG, GG, P = Q.ProfGuide, Q.GearGuide, Q.Planner
local PL = {}
Q.Places = PL

-- what a craft asks for near you, by the game's own name of it (ForeverDB sfocus / sfobj: the objects that count as one)
PL.NAMES = { anvil = "Anvil", forge = "Forge", fire = "Cooking fire", moonwell = "Moonwell" }
local FOCUS = { anvil = { anvil = true }, forge = { forge = true }, fire = { ["cooking fire"] = true }, moonwell = { moonwell = true } }
local OWN = { A = 2, H = 4 }
-- on the other side's ground? (not asked for a moonwell: the closest one counts, "regardless of faction" as he said for EyeKneed - but it is said when the other side guards it)
local function theirs(p)
  local area = D.db.area
  local function mask(id) local a = id and id ~= 0 and area and area[id]; return type(a) == "table" and tonumber(a[5]) or 0 end
  local m = mask(D:SubZoneAt(p.i, p.x, p.y))
  if m == 0 then m = mask(D:ZoneAt(p.i, p.x, p.y)) end
  return m ~= 0 and m ~= OWN[Q.player.faction]
end
-- all spots of a kind, one for those within a few steps: { { p = point, k = "o123" }, ... }; worked out once
local spots, spotsOf, side = {}, nil, nil
local function all(kind)
  if spotsOf ~= D.db or side ~= Q.player.faction then spots, spotsOf, side = {}, D.db, Q.player.faction end
  if spots[kind] then return spots[kind] end
  local out, grid = {}, {}
  for f, name in pairs(D.db.sfocus or {}) do
    if type(name) == "string" and FOCUS[kind][name:lower()] then
      for _, o in ipairs(D.db.sfobj and D.db.sfobj[f] or {}) do
        for _, p in ipairs(D:Points("o" .. o)) do
          if D.Open(p) and p.x and p.y then
            local cell = p.i .. ":" .. math.floor(p.x / 25) .. ":" .. math.floor(p.y / 25)
            if not grid[cell] then grid[cell] = true; out[#out + 1] = { p = p, k = "o" .. o } end
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) if a.p.i ~= b.p.i then return a.p.i < b.p.i end if a.p.x ~= b.p.x then return a.p.x < b.p.x end return a.p.y < b.p.y end)
  spots[kind] = out
  return out
end
-- the one you get to first from a place (else from where you are): point, "o123", seconds; nil: none known
function PL.Find(kind, from)
  if not (FOCUS[kind] and D:Ready() and D.db) then return nil end
  local l = all(kind)
  if kind ~= "moonwell" then
    local mine = {}
    for _, e in ipairs(l) do
      if e.foe == nil then e.foe = theirs(e.p) end
      if not e.foe then mine[#mine + 1] = e end
    end
    l = mine
  end
  if #l == 0 then return nil end
  local e, t = P.NearestOfList(l, from)
  if e then return e.p, e.k, t end
end
-- people of the other side only within 150 yards of it? (looked up once for a point, on a click)
local guarded = {}
function PL.Guarded(p)
  local key = Q.player.faction .. p.i .. ":" .. math.floor(p.x) .. ":" .. math.floor(p.y)
  if guarded[key] ~= nil then return guarded[key] end
  local other, yes = Q.player.faction == "H" and "A" or "H", theirs(p)
  if not yes then
    for id, f in pairs(D.db.nfac or {}) do
      if f == other then
        for _, q in ipairs(D:Points("c" .. id)) do
          if q.i == p.i and not q.dungeon and q.x and (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 < 150 * 150 then yes = true break end
        end
      end
      if yes then break end
    end
  end
  guarded[key] = yes
  return yes
end
-- the zone a point lies in, in your language
function PL.Zone(p)
  local m = p and D:MapPos(p)
  return m and Q.Hub and Q.Hub.MapName and Q.Hub.MapName(m) or nil
end
-- (in the big window when it's open, else in the chat)
local function say(text) local HB = Q.Hub; if not (HB and HB.Say and HB.Say(text, 6)) then Q:Print(text) end end
PL.Say = say
local function lead(p, name, careful)
  local z = PL.Zone(p)
  if not GG.WayTo(p, name) then say(L["EverArrow can't show the way there."]) return false end
  say(L("The arrow leads you to %s.", name .. (z and ", " .. z or "")) .. (careful and PL.Guarded(p) and " " .. L["Careful: the other side's people stand near it."] or ""))
  return true
end
PL.Lead = lead
-- to the nearest anvil, forge ...; false: none known, or you follow a list of /way points of your own, which it would end
function PL.Go(kind)
  if Q.Way and type(Q.Way.queue) == "table" and #Q.Way.queue > 0 then return false end
  local p = PL.Find(kind)
  return p ~= nil and lead(p, L[PL.NAMES[kind]], true)
end
-- which of them a craft that can't be made here is missing. name: as the game says it, place: the game says it is something that has to stand near you (nil: it doesn't tell)
local LINE = { [164] = "anvil", [202] = "anvil", [186] = "forge", [185] = "fire" }
local SPELL = { [18560] = "moonwell" }
PL.SPELL = SPELL
function PL.Kind(spell, name, place)
  if place == false then return nil end
  local n = type(name) == "string" and name:lower() or ""
  for kind, t in pairs(FOCUS) do if t[n] then return kind end end
  -- (another language: the game's name doesn't tell, the profession does)
  if place and not D.ENGLISH then
    local r = D.db.recipe and D.db.recipe[spell]
    -- (what is made of or smelted into Dark Iron needs the black anvil and forge of Blackrock Depths)
    if r and (r.m == 11371 or r.re and r.re[11371]) then return nil end
    return SPELL[spell] or r and LINE[r.s] or nil
  end
end

-- ------------------------------------------------------------------ who teaches
local CLASS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local function toOne(keys)
  if #keys == 0 then return false end
  table.sort(keys)
  local p, k = P.NearestOf(keys, D.Open)
  return p ~= nil and lead(p, D:Name(k))
end
local function none() say(L["No trainer for that is known on your side."]) return false end
-- (t = 0: a class trainer of class cl; 1: riding. Only who is of your own side for sure)
local function trainers(ok)
  local keys = {}
  for npc, t in pairs(D.db.trainer or {}) do
    if type(t) == "table" and ok(t, npc) and PG.Ours(npc) and D:Faction(npc) ~= nil then keys[#keys + 1] = "c" .. npc end
  end
  return keys
end
function PL.ClassTrainer()
  local cl = CLASS[Q.player.class or ""]
  -- (the ones in the starting areas only teach the first levels)
  local caps = D.db.spf and D.db.spf.ClassTrainerCaps or {}
  local lv = math.min(60, Q.player.level or 1)
  return toOne(trainers(function(t, npc) return t.t == 0 and t.cl == cl and (tonumber(caps[npc]) or 0) >= lv end))
    or toOne(trainers(function(t) return t.t == 0 and t.cl == cl end)) or none()
end
function PL.RidingTrainer() return toOne(trainers(function(t) return t.t == 1 end)) or none() end
-- somebody who teaches a profession you don't have
function PL.FirstTrainer(line)
  local _, _, npc = PG.Rank(line, 0, 0)
  local p = npc and P.NearestPoint(D:Points("c" .. npc), D.Open)
  return p ~= nil and lead(p, D:Name("c" .. npc)) or none()
end
-- an auction house of your side
function PL.Auction()
  local n = Q.Desk.Nearest()
  if not n then say(L["No auction house of your side is known."]) return false end
  return lead(n.p, n.name or L["Auction house"])
end
