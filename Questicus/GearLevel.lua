-- Gear for the level you are (user 2026-12-23: "gearing guide is for more then just 60 when under 60 it should serve as a tool
-- to guide you to you next best piece of gear at or near your level ... a gauge of geared you from poorly to twinked out",
-- "all my best options for that slot in a adjustable level range, and not just from quests but also dungeons and auction house").
-- GearLow.lua holds the items for level 1 to 59 with their stats; this scores them for your spec against what you wear
-- (Gear.lua's points), without waiting for the game to load them. Pages: HubPages.lua (Gearing guide, Character,
-- Dungeons). Tooltips: GearWhy.lua.
local Q = Questicus
local L = Q.L
local D = Q.Data
local G = Q.Gear
local GG = Q.GearGuide
local GL = Q.GearList
local GV = {}
Q.GearLevel = GV
local floor, max, min = math.floor, math.max, math.min

GV.TOP = 60                          -- from here on the lists for level 60 (GearList.lua) take over
function GV.On() return (Q.player.level or 1) < GV.TOP end
-- where things come from, in the order they're listed; what each is called
GV.KINDS = { "q", "d", "c", "v", "p", "w", "a" }
GV.KIND_NAME = { q = "Quests", d = "Dungeons", c = "Crafted", v = "Vendors and reputation", p = "PvP", w = "Other drops", a = "Auction house" }
GV.KIND_ICON = { q = "Interface\\GossipFrame\\AvailableQuestIcon", d = Q.MEDIA .. "p_portal", c = "Interface\\Icons\\Trade_BlackSmithing",
  v = "Interface\\Icons\\INV_Misc_Coin_02", p = "Interface\\Icons\\INV_BannerPVP_02", w = "Interface\\Icons\\INV_Misc_Bag_10", a = "Interface\\Icons\\INV_Misc_Coin_16" }
-- (how sure you are to get it: what weighs in when only the next piece is shown)
local SURE = { q = 1, d = 0.95, v = 0.95, p = 0.95, c = 0.9, w = 0.8, a = 0.8 }

-- ------------------------------------------------------------------ the items, read once for your class and side
local SLOT = { h = "head", n = "neck", s = "shoulder", b = "back", c = "chest", w = "wrist", g = "hands", t = "waist", l = "legs", f = "feet",
  r = "finger", k = "trinket", ["1"] = "onehand", o = "offhand", ["2"] = "twohand", x = "ranged" }
local LOC = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [5] = "INVTYPE_CHEST", [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS",
  [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND", [11] = "INVTYPE_FINGER", [12] = "INVTYPE_TRINKET", [13] = "INVTYPE_WEAPON",
  [14] = "INVTYPE_SHIELD", [15] = "INVTYPE_RANGED", [16] = "INVTYPE_CLOAK", [17] = "INVTYPE_2HWEAPON", [20] = "INVTYPE_ROBE", [21] = "INVTYPE_WEAPONMAINHAND",
  [22] = "INVTYPE_WEAPONOFFHAND", [23] = "INVTYPE_HOLDABLE", [25] = "INVTYPE_THROWN", [26] = "INVTYPE_RANGEDRIGHT", [28] = "INVTYPE_RELIC" }
local OFSLOT = {}
for k, v in pairs({ HEAD = "head", NECK = "neck", SHOULDER = "shoulder", CLOAK = "back", CHEST = "chest", ROBE = "chest", WRIST = "wrist", HAND = "hands",
  WAIST = "waist", LEGS = "legs", FEET = "feet", FINGER = "finger", TRINKET = "trinket", WEAPON = "onehand", WEAPONMAINHAND = "onehand", WEAPONOFFHAND = "offhand",
  HOLDABLE = "offhand", SHIELD = "offhand", ["2HWEAPON"] = "twohand", RANGED = "ranged", RANGEDRIGHT = "ranged", THROWN = "ranged" }) do OFSLOT["INVTYPE_" .. k] = v end
function GV.SlotOf(loc) return OFSLOT[loc or ""] end

local function side() local f = Q.player.faction; return (f == "H" or f == "Horde") and "H" or "A" end
local function readStats(t)
  local out = {}
  for c, v in t:gmatch("(%a)(%-?[%d%.]+)") do local k = GL.STATS[c]; if k then out[k] = tonumber(v) end end
  return out
end
local bySlot, byId, readFor
-- breathe: called now and then, to go on in the next frame; kept only when it's whole
local function load(breathe)
  local p = Q.player
  local key = tostring(p.classID) .. ":" .. side()
  if readFor == key then return end
  local bySlot_, byId_, class = {}, {}, p.classID
  local me = side()
  for _, line in ipairs(GL.LOW or {}) do
    for rec in line:gmatch("[^|]+") do
      if breathe then breathe() end
      local id, s, inv, cls, sub, il, mask, sd, need, st, suf, q, src =
        rec:match("^(%d+),(%w),(%d+)%.(%d+)%.(%d+),(%d+),(%d*),(%a*),(%w*),([^,]*),([%d:]*),(%d),(.*)$")
      if id and (sd == "" or sd == me) and (mask == "" or Q.HasBit(tonumber(mask), class)) then
        id = tonumber(id)
        local set, pts = suf:match("^(%d+):(%d+)$")
        local e = { id = id, slot = SLOT[s], il = tonumber(il), q = tonumber(q), need = {}, raw = st, set = tonumber(set), p = tonumber(pts), srcText = src,
          it = { id = id, loc = LOC[tonumber(inv)], class = tonumber(cls), sub = tonumber(sub), req = 0, ilvl = tonumber(il), quality = tonumber(q) } }
        for k, lv in need:gmatch("(%a)(%d+)") do e.need[k] = tonumber(lv) end
        -- (only its pattern drops: no dungeon to run for the piece itself - T-0036)
        if src:find("c%d") and src:find("d%d") and Q.Data:CraftedOnly(id) then
          local l = {}
          for x in src:gmatch("[^;]+") do if x:sub(1, 1) ~= "d" then l[#l + 1] = x end end
          e.srcText, e.need.d, e.need.w = table.concat(l, ";"), nil, nil
        end
        -- (what your class can never put on: not even kept)
        if e.it.loc and G:CanUse(e.it, 60, true, true) then
          byId_[id] = e
          bySlot_[e.slot] = bySlot_[e.slot] or {}
          table.insert(bySlot_[e.slot], e)
        end
      end
    end
  end
  readFor, bySlot, byId = key, bySlot_, byId_
end
function GV.Warm(breathe) if GV.On() and Q.player and Q.player.classID then load(breathe) end end
-- an item of the level lists, in the shape GearGuide's own have: { side, src = { { kind, a, b, id, own }, ... } }; nil: none of them
function GV.Item(id)
  if not (Q.player and Q.player.classID) then return nil end
  load()
  local e = byId[id]
  if not e then return nil end
  if not e.src then
    e.src = {}
    for s in e.srcText:gmatch("[^;]+") do
      local k, a, b = s:match("^(%a)(%d*):?(%d*)")
      e.src[#e.src + 1] = { k, tonumber(a), tonumber(b), id = id, own = s:find("!", 1, true) ~= nil or nil }
    end
  end
  return e
end

-- ------------------------------------------------------------------ scores
local suffixes = {}
local function suffix(id)
  local s = suffixes[id]
  if not s then s = readStats(GL.SUFFIX[id] or ""); suffixes[id] = s end
  return s
end
local setCache = {}
local function sufSet(n)
  local s = setCache[n]
  if not s then
    s = {}
    for id in (GL.SUFSETS[n] or ""):gmatch("%d+") do s[#s + 1] = tonumber(id) end
    setCache[n] = s
  end
  return s
end
-- the stats of an item; one with a random suffix ("of the Bear"): with the suffix that is best for these weights. 2nd: that suffix
local memo = {}                      -- [role] = { ["set:points"] = suffix }: many items share both
local function best(e, w, m)
  e.base = e.base or readStats(e.raw)
  if not e.set then return e.base, nil end
  local mk = e.set * 1000 + e.p
  local tid = m[mk]
  if not tid then
    local top
    for _, id in ipairs(sufSet(e.set)) do
      local v = 0
      for k, u in pairs(suffix(id)) do v = v + floor(u * e.p / 10000) / (G.PCT[k] or 1) * (w[k] or 0) end
      if not top or v > top then top, tid = v, id end
    end
    m[mk] = tid
  end
  return GV.With(e, tid), tid
end
-- the stats of an item with one certain suffix
function GV.With(e, tid)
  local st = {}
  for k, v in pairs(e.base) do st[k] = v end
  for k, u in pairs(tid and suffix(tid) or {}) do
    local v = floor(u * e.p / 10000) / (G.PCT[k] or 1)
    if v ~= 0 then st[k] = (st[k] or 0) + v end
  end
  return st
end
-- a slot's items, scored for a spec against what you wear: { { e, score, gain, old, worn, st, suffix, slot }, ... }, best first; 2nd: still
-- loading what you wear. Kept until your gear, level or weights change. lo, hi: only what is for these levels has to be in it
-- (the rest is worked out when somebody looks that far)
local cache, stamp = {}, nil
local function state() return tostring(G.ver) .. ":" .. tostring(Q.player.level) .. ":" .. tostring(readFor) end
function GV.Scored(slot, role, lo, hi)
  load()
  role = role or GG.Role()
  if stamp ~= state() then stamp, cache, memo = state(), {}, {} end
  local key = role .. ":" .. slot
  local w, lv = G:Weights(role), Q.player.level or 1
  local c0 = cache[key]
  if c0 and c0.lo <= (lo or 1) and c0.hi >= (hi or 59) then return c0, false end
  lo, hi = min(lo or 1, max(1, lv - 20), c0 and c0.lo or 59), max(hi or 59, min(59, lv + 6), c0 and c0.hi or 1)
  memo[role] = memo[role] or {}
  local out, loading = {}, not G.WornReady()
  -- (each hand has a list of its own: what a weapon is worth there)
  local hand = slot == "onehand" and 16 or slot == "offhand" and 17 or nil
  local function take(list)
    for _, e in ipairs(list or {}) do
      -- (a level you haven't reached: armor and all as it will be then)
      local need, far = 99, 0
      for _, n in pairs(e.need) do need, far = min(need, n), max(far, n) end
      local st, sid
      if need <= hi and far >= lo then st, sid = best(e, w, memo[role]) end
      local c = st and G.Compare({ it = e.it, st = st }, max(lv, need), false, role, true, hand)
      if st and c == nil then loading = true
      elseif c and c.new > 0 then
        out[#out + 1] = { e = e, id = e.id, score = c.new, gain = c.gain, old = c.old, empty = c.empty, worn = GV.IsWorn(e.id, sid), st = st, suffix = sid, slot = slot, inv = c.slot }
      end
    end
  end
  take(bySlot[slot])
  -- (a weapon in each hand: the one-handed ones are for both)
  if slot == "offhand" and GG.TWO_ONE[role] and G.CanDual(hi) then take(bySlot.onehand) end
  table.sort(out, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.id < b.id end)
  out.lo, out.hi = lo, hi
  if not loading then cache[key] = out end
  return out, loading
end

-- one item of the lists, scored; nil: not one of them, or nothing for you
function GV.Of(id, role)
  local e = GV.Item(id)
  if not e then return nil end
  local need = 99
  for _, n in pairs(e.need) do need = min(need, n) end
  local l, loading = GV.Scored(e.slot, role, need, need)
  local top
  for _, x in ipairs(l) do if x.id == id then top = x break end end
  -- (a weapon for either hand: where it gains more)
  if e.slot == "onehand" and GG.TWO_ONE[role or GG.Role()] then
    local o, l2 = GV.Scored("offhand", role, need, need)
    loading = loading or l2
    for _, x in ipairs(o) do if x.id == id and (not top or x.gain > top.gain) then top = x break end end
  end
  return top, loading
end

-- ------------------------------------------------------------------ what you can still get
-- the kinds of source that are open to you, with the level each is for: { q = 12, a = 14 }; quests you've done are gone, and so is
-- what only a crafter of another trade can wear
local function open(x)
  local e = GV.Item(x.id)
  local out, any = {}, false
  -- (a craft of a trade you don't have: the finished item from the auction house or nothing, never a pattern)
  if GG.OwnCraft(x.id) then return nil end
  local cs = e.need.c and GG.CraftSource(x.id)
  local mine = cs and GG.CraftOf(cs).state ~= "none"
  for k, n in pairs(e.need) do
    local ok = true
    local pv                                            -- (it comes from PvP: a kind of its own)
    if k == "q" then
      ok = false
      for _, s in ipairs(e.src) do if s[1] == "q" and GG.Mine(s) and not Q.Quests.done[s[2]] then if GG.IsPvP(s) then pv = true else ok = true end end end
      -- (the reward of one you've done: when you have it)
      ok = ok or G.IsWornID(x.id) or GG.Have(x.id)
    elseif k == "v" then
      ok = false
      for _, s in ipairs(e.src) do if (s[1] == "v" or s[1] == "r") and GG.Mine(s) then if GG.IsPvP(s) then pv = true else ok = true end end end
    elseif k == "c" and not mine then
      ok = false
      if not (cs and cs.own) and (not out.a or n < out.a) and not e.need.a then out.a = n; any = true end
    end
    if ok then out[k] = n; any = true end
    if pv and (GG.PvPOn() or G.IsWornID(x.id) or GG.Have(x.id)) then out.p = min(out.p or 99, n); any = true end
  end
  return any and out or nil
end
local function denied(id) return G.Learned().deny and G.Learned().deny[id] end
-- a random enchantment at the auction house: the item is the best one that was for sale at the last scan, not the best there could be (user
-- 2026-12-24: "just straight up show the item for sale"). true: x stays as it is; else that one's { suffix, score, gain, worn, st }; false: none was
-- up (2nd: one was, but it's worth nothing to you)
local function forSale(x, role)
  if not x.suffix or GV.Own(x) then return true end
  local at, looked = GV.OnSale(x.id)
  if not looked then return true end               -- (nobody has looked yet)
  local s, same = GV.BestOnSale(x, role)
  if not s then return false end
  if same then return true end
  if s.score <= 0 then return false, true end
  return { suffix = s.id, score = s.score, gain = x.gain + s.score - x.score, worn = GV.IsWorn(x.id, s.id), st = GV.With(x.e, s.id) }
end
-- a slot's options between two levels, best score first: the scored ones, each with .need, .kind (the surest source) and .kinds.
-- kinds: { q = true, ... } or nil = all. 2nd: loading
-- free: whatever it costs and whatever is for sale; 3rd: how many auction house items were left out (your limits, or not for sale)
function GV.Options(slot, lo, hi, kinds, role, free)
  local list, loading = GV.Scored(slot, role, lo, hi)
  local out, dear, mixed = {}, 0, false
  local limits = not free and Q.GearBudget.On()
  for _, x in ipairs(list) do
    local ks = not denied(x.id) and open(x)
    local cut
    if ks and limits and ks.a and not Q.GearBudget.Fits(x) then
      cut = ks.a >= lo and ks.a <= hi and (not kinds or kinds.a)
      ks.a = nil
    end
    -- (only where it counts: for these levels, with the auction house among the sources)
    local sale = true
    if ks and not free and ks.a and ks.a >= lo and ks.a <= hi and (not kinds or kinds.a) then
      local useless
      sale, useless = forSale(x, role)
      if not sale then cut, ks.a = not useless, nil end
    end
    if ks then
      local kind, need, top
      for k, n in pairs(ks) do
        if n >= lo and n <= hi and (not kinds or kinds[k]) and (not top or SURE[k] > top or SURE[k] == top and k < kind) then kind, need, top = k, n, SURE[k] end
      end
      if kind then
        local o = { id = x.id, e = x.e, score = x.score, gain = x.gain, worn = x.worn, empty = x.empty, st = x.st, suffix = x.suffix, slot = slot,
          need = need, kind = kind, kinds = ks, inv = x.inv, role = role }
        if kind == "a" and type(sale) == "table" then for k, v in pairs(sale) do o[k] = v end; mixed = true end
        out[#out + 1] = o
      elseif cut then dear = dear + 1 end             -- (still listed when you can get it another way)
    end
  end
  if mixed then table.sort(out, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.id < b.id end) end
  return out, loading, dear
end
-- the level range you look at: what you set, else a little below you to a little above
GV.BELOW, GV.ABOVE = 10, 2
function GV.Range()
  local r, lv = type(Q.char.gearRange) == "table" and Q.char.gearRange or {}, Q.player.level or 1     -- (only the ends you moved are kept)
  local lo, hi = lv - (tonumber(r.below) or GV.BELOW), lv + (tonumber(r.above) or GV.ABOVE)
  return max(1, min(59, lo)), max(1, min(59, hi))
end
-- end = "lo" / "hi", by so many levels (kept as levels below and above you: the range moves along with you)
function GV.Shift(which, by)
  local lo, hi = GV.Range()
  local lv = Q.player.level or 1
  if which == "lo" then lo = max(1, min(hi, lo + by)) else hi = min(59, max(lo, hi + by)) end
  if type(Q.char.gearRange) ~= "table" then Q.char.gearRange = {} end
  if which == "lo" then Q.char.gearRange.below = lv - lo else Q.char.gearRange.above = hi - lv end
end
function GV.ResetRange() Q.char.gearRange = nil end

-- (nothing that is for twenty levels below you is among the best any more)
function GV.Floor(lv) return max(1, lv - 20) end

-- ------------------------------------------------------------------ where from, and leading you there
-- in your bags, to put on (not what you wear, nor what lies in the bank)
function GV.InBags(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not f or G.IsWornID(id) then return false end
  local ok, n = pcall(f, id)
  return ok and not Q.Secret(n) and (tonumber(n) or 0) > 0
end
-- the same with a random enchantment: only the item with that very one is the item listed ("of the Bear" isn't "of the Owl")
function GV.IsWorn(id, sid)
  if not sid then return G.IsWornID(id) end
  return G.IsWorn(id, GV.SuffixLink(id, sid))
end
-- the link of a bag's item with that enchantment, nil: none
local bagHas, bagAt = {}, -1
function GV.BagLink(id, sid)
  local n = C_Container and C_Container.GetContainerNumSlots
  local get = C_Container and C_Container.GetContainerItemLink
  if not (n and get) then return nil end
  local now = GetTime and GetTime() or 0
  if now ~= bagAt then
    bagHas, bagAt = {}, now
    for bag = 0, 4 do
      for s = 1, tonumber((n(bag))) or 0 do
        local l = get(bag, s)
        local x = type(l) == "string" and not Q.Secret(l) and GV.SuffixOf(l)
        if x then bagHas[(l:match("item:(%d+)") or "") .. ":" .. x] = l end
      end
    end
  end
  return bagHas[id .. ":" .. sid]
end
-- where a listed item is, when you have it: "worn", "bags", "bank", nil (the bank's enchantments nobody can read from afar)
function GV.Own(x)
  if x.worn then return "worn" end
  if x.suffix then return GV.BagLink(x.id, x.suffix) and "bags" or nil end
  return GV.InBags(x.id) and "bags" or not G.IsWornID(x.id) and GG.Have(x.id) and "bank" or nil
end
-- the source an option is listed with, as text (short: for a narrow line)
function GV.Where(x, short)
  local e = GV.Item(x.id)
  local own = GV.Own(x)
  if own then return own == "worn" and L["you wear it"] or own == "bags" and L["in your bags"] or L["in your bank"] end
  if x.kind == "a" then
    local pr, how
    if Q.ProfGuide and Q.ProfGuide.Price then pr, how = Q.ProfGuide.Price(x.id) end
    -- (a random enchantment: only the price of the very one it's listed with; not known: none, never another one's)
    if x.suffix and x.e and GV.BestOnSale then
      local o, same = GV.BestOnSale(x)
      if o and same then pr, how = o.price, "auction" else pr = nil end
    end
    -- (short: the narrow panel, where the price was cut off)
    if short and pr and how == "auction" then return L("Auction: %s", Q.ProfGuide.Coin(pr)) end
    if pr and how == "auction" then return L("Auction house: about %s", Q.ProfGuide.Coin(pr)) end
    if short then return L["Auction house"] end
    local cs = GG.CraftSource(x.id)
    if cs and GG.CraftOf(cs).state == "none" then return GG.CraftText(cs) end
    return x.kinds and x.kinds.c and L["Auction house, or have it crafted"] or L["Auction house, when somebody sells it"]
  end
  for _, s in ipairs(e.src) do
    if GG.Mine(s) then
      if (x.kind == "p") ~= GG.IsPvP(s) then -- (listed for the other)
      elseif x.kind == "p" or x.kind == "q" and s[1] == "q" and not Q.Quests.done[s[2]] or x.kind == "d" and s[1] == "d" and D:Dungeon(s[3] or 0)
        or x.kind == "c" and s[1] == "c" or x.kind == "v" and (s[1] == "v" or s[1] == "r") or x.kind == "w" and s[1] == "d" then
        return GG.SrcText(s) or L["Source not known yet"], s
      end
    end
  end
  return GG.Where(x.id)
end
-- a click on it: "quest", "dungeon", "shop", "craft", "way" ... what was done, nil: only said where it comes from
function GV.Go(x)
  local own = GV.Own(x)
  if own == "worn" or own == "bags" then return nil end
  if own == "bank" then Q:Print(GG.Name(x.id) .. ": " .. L["in your bank"]) return "bank" end
  if x.kind == "a" then
    if GG.Shopping(x.id, 1) then
      -- (the list knows the item, not its enchantment: said here)
      if x.suffix then
        local st = L("Look for: %s (%s).", GV.FullName(x, GG.Name(x.id)), GV.SuffixText(x) or "")
        Q:Print((st:gsub(" ?%(%)", ""):gsub("（）", "")))       -- (an enchantment too small to give any stats)
      end
      return "shop"
    end
  elseif x.kind == "q" or x.kind == "d" or x.kind == "w" then
    local _, s = GV.Where(x)
    if s and x.kind == "q" then GG.Focus(s[2]); return "quest"
    elseif s and x.kind == "d" then GG.Dungeon(s[3]); return "dungeon"
    elseif s and (s[2] or 0) > 0 then
      local bp = Q.Planner.NearestPoint(D:Points("c" .. s[2]))
      if bp and GG.WayTo(bp, D:Name("c" .. s[2])) then return "way" end
    end
  elseif x.kind == "c" then
    for _, s in ipairs(GV.Item(x.id).src) do if s[1] == "c" then local did = GG.CraftGo(x.id, s); if did then return did end end end
  else return GG.Go(x.id) end
  Q:Print(GG.Name(x.id) .. ": " .. GV.Where(x))
end

-- ------------------------------------------------------------------ the next pieces
-- a two-hander or something in each hand: what is left out ({ [slot] = true }), by what gains more
local function hands(pick)
  local two = pick("twohand")
  local one, off = pick("onehand"), pick("offhand")
  if not two and not one and not off then return {} end
  local a, b = two or 0, (one or 0) + (off or 0)
  return a > b and { onehand = true, offhand = true } or { twohand = true }
end
local MANY = { finger = 2, trinket = 2 }
-- (epics anybody can wear from level 1 sit at the auction house for a fortune: in the lists, not the next thing to get)
local function sure(x) return not (x.kind == "a" and (x.e.q or 0) >= 4) end
local function nextOf(slot, lo, hi)
  local l, loading = GV.Options(slot, lo, hi)
  local out = {}
  for _, x in ipairs(l) do if x.gain > 0.05 and not x.worn and sure(x) then x.pull = x.gain * SURE[x.kind]; out[#out + 1] = x end end
  table.sort(out, function(a, b) if a.pull ~= b.pull then return a.pull > b.pull end return a.id < b.id end)
  return out, loading
end
local function collect(lo, hi, each, whole)
  local got, loading = {}, false
  for _, s in ipairs(GG.SLOTS) do
    if s ~= "relic" then
      local l, ld = nextOf(s, lo, hi)
      got[s] = l
      loading = loading or ld
    end
  end
  -- (you hold a two-hander: each half alone is measured against all of it. The best two together may still beat it: both are
  -- shown then, each with its part of what the pair gains)
  local mh = GetInventoryItemLink and GetInventoryItemLink("player", 16)
  local two = mh and select(9, Q.GetItemInfo(mh)) == "INVTYPE_2HWEAPON"
  if two and not whole then
    local function first(slot, not_)
      for _, x in ipairs(GV.Options(slot, lo, hi)) do if not x.worn and sure(x) and x.id ~= not_ then return x end end
    end
    local a = first("onehand")
    local b = a and first("offhand", a.id)
    local old = a and a.score - a.gain or 0
    local gain = a and b and a.score + b.score - old or 0
    if gain > 0.05 and gain > max(a.gain, b.gain) then
      for s, x in pairs({ onehand = a, offhand = b }) do
        local y = {}
        for k, v in pairs(x) do y[k] = v end
        y.gain = gain * x.score / (a.score + b.score)
        y.pull = y.gain * SURE[x.kind]
        y.pair = s == "onehand" and b.id or a.id
        got[s] = { y }
      end
    end
  end
  if whole then whole(got) return loading end
  -- (one of a kind drops once: a weapon for the main hand isn't the off hand's pick too)
  local main = got.onehand and got.onehand[1]
  if main and got.offhand then
    local o = {}
    for _, x in ipairs(got.offhand) do if x.id ~= main.id then o[#o + 1] = x end end
    got.offhand = o
  end
  local skip = hands(function(s) return got[s] and got[s][1] and got[s][1].pull end)
  for _, s in ipairs(GG.SLOTS) do if got[s] and not skip[s] then each(s, got[s]) end end
  return loading
end
-- your next best pieces, one per slot (two rings, two trinkets), biggest step first
-- 3rd: what they cost at the auction house together, when you set a budget for it: the best for that money then
function GV.Next(most)
  local out, lv = {}, Q.player.level or 1
  local B = Q.GearBudget
  local total = B.On() and B.Total()
  if total then
    local spent
    local loading = collect(GV.Floor(lv), lv, nil, function(got) out, spent = B.Pick(got, total) end)
    table.sort(out, function(a, b) if a.pull ~= b.pull then return a.pull > b.pull end return a.id < b.id end)
    return out, loading, spent
  end
  local loading = collect(GV.Floor(lv), lv, function(s, l) for i = 1, min(#l, MANY[s] or 1) do out[#out + 1] = l[i] end end)
  table.sort(out, function(a, b) if a.pull ~= b.pull then return a.pull > b.pull end return a.id < b.id end)
  for i = #out, (most or 8) + 1, -1 do out[i] = nil end
  return out, loading
end
-- what the next levels unlock that beats what you wear and anything you could get now
function GV.Soon(most)
  local out, lv = {}, Q.player.level or 1
  if lv >= 59 then return out, false end
  local loading = collect(lv + 1, min(59, lv + 6), function(s, l)
    local now = nextOf(s, GV.Floor(lv), lv)[1]
    for _, x in ipairs(l) do if not now or x.gain > now.gain + 0.05 then out[#out + 1] = x; break end end
  end)
  table.sort(out, function(a, b) if a.need ~= b.need then return a.need < b.need end return a.gain > b.gain end)
  for i = #out, (most or 5) + 1, -1 do out[i] = nil end
  return out, loading
end
-- the dungeons about your level with upgrades: { area, points, items = { id, ... } } like GearGuide's
function GV.Dungeons(most)
  local by, lv = {}, Q.player.level or 1
  local loading = false
  for _, s in ipairs(GG.SLOTS) do
    if s ~= "relic" then
      local l, ld = GV.Options(s, GV.Floor(lv), min(59, lv + 3), { d = true })
      loading = loading or ld
      local seen = {}
      for _, x in ipairs(l) do
        if x.gain > 0.05 and not x.worn then
          for _, src in ipairs(GV.Item(x.id).src) do
            local a = src[1] == "d" and src[3]
            if a and a > 0 and D:Dungeon(a) and not seen[a] then
              seen[a] = true
              by[a] = by[a] or { area = a, points = 0, items = {}, got = {} }
              -- (a weapon for either hand comes by twice: once, with what gains more)
              local had = by[a].got[x.id]
              if not had then table.insert(by[a].items, x.id) end
              by[a].points = by[a].points + max(0, x.gain - (had or 0))
              by[a].got[x.id] = max(had or 0, x.gain)
            end
          end
        end
      end
    end
  end
  local out = {}
  for _, r in pairs(by) do out[#out + 1] = r end
  table.sort(out, function(a, b) if a.points ~= b.points then return a.points > b.points end return a.area < b.area end)
  for i = #out, (most or 5) + 1, -1 do out[i] = nil end
  return out, loading
end

-- ------------------------------------------------------------------ how well geared you are
-- by item level: what you wear against what quests hand out around your level and the best there is (GL.TYPICAL, GL.TOP)
GV.WORDS = { { 0.15, "Poorly geared" }, { 0.35, "Undergeared" }, { 0.55, "Average gear" }, { 0.72, "Well geared" }, { 0.9, "Very well geared" }, { 9, "Twinked out" } }
GV.MID = 0.45                          -- where "usual for your level" is on the bar
local INV = { head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 }, hands = { 10 }, waist = { 6 }, legs = { 7 }, feet = { 8 },
  finger = { 11, 12 }, trinket = { 13, 14 }, ranged = { 18 } }
local function level(inv)
  local link = GetInventoryItemLink and GetInventoryItemLink("player", inv)
  if not link or Q.Secret(link) then return 0, false end
  local it = G.ItemInfo(link)
  if not it then return 0, true end
  return tonumber(it.ilvl) or 0, false, it.loc
end
function GV.Place(avg, usual, top)
  if avg <= usual then
    local low = usual * 0.4
    return max(0, min(1, (avg - low) / max(0.1, usual - low))) * GV.MID
  end
  return GV.MID + max(0, min(1, (avg - usual) / max(0.1, top - usual))) * (1 - GV.MID)
end
-- { avg, usual, top (item levels), f = 0 to 1, word, score, best (points of all you wear, and of the best you could wear now), slots, empty }; loading
function GV.Gauge()
  local lv, cls = max(1, min(59, Q.player.level or 1)), Q.player.class
  local from = GL.FROM[cls]
  if not from then return nil, false end
  local sum, n, none, loading = 0, 0, 0, false
  for s, at in pairs(from) do
    if at <= lv then
      local v
      if s == "weapon" then
        local a, l1, loc = level(16)
        local b, l2 = level(17)
        loading = loading or l1 or l2
        -- (something in the off hand never makes it less)
        v = loc ~= "INVTYPE_2HWEAPON" and b > 0 and max(a, (a + b) / 2) or a
      else
        -- (rings and trinkets: the better of the two)
        v = 0
        for _, inv in ipairs(INV[s] or {}) do local a, l1 = level(inv); loading = loading or l1; v = max(v, a) end
      end
      n, sum = n + 1, sum + v
      if v == 0 then none = none + 1 end
    end
  end
  if n == 0 then return nil, loading end
  local avg, usual, top = sum / n, GL.TYPICAL[lv], GL.TOP[cls][lv]
  top = max(top, usual + 2)              -- (the first levels: hardly anything beats the usual)
  local f = GV.Place(avg, usual, top)
  local word
  for _, x in ipairs(GV.WORDS) do if f < x[1] then word = x[2]; break end end
  -- (the points: what you wear, and the best of every slot at your level)
  local role = GG.Role()
  local have = G.TotalWorn(role, G:Weights(role))
  local by, mainID = {}, nil               -- (GG.SLOTS has the main hand before the off hand)
  for _, s in ipairs(GG.SLOTS) do
    if s ~= "relic" then
      local l, ld = GV.Options(s, GV.Floor(lv), lv, nil, role, true)
      loading = loading or ld
      by[s] = 0
      local n = 0
      for _, x in ipairs(l) do
        if n < (MANY[s] or 1) and (x.worn or sure(x)) and not (s == "offhand" and x.id == mainID) then
          n = n + 1
          by[s] = by[s] + x.score
          if s == "onehand" then mainID = x.id end
        end
      end
    end
  end
  local all = 0
  for s, v in pairs(by) do if s ~= "twohand" and s ~= "onehand" and s ~= "offhand" then all = all + v end end
  all = all + max(by.twohand or 0, (by.onehand or 0) + (by.offhand or 0))
  if not have then loading = true end
  return { avg = avg, usual = usual, top = top, f = f, word = word, score = have or 0, best = max(all, have or 0), slots = n, empty = none }, loading
end

-- ------------------------------------------------------------------ for tooltips
-- where a score stands among everything for that slot at your level: rank, the best score
function GV.Rank(slot, score, role, id)
  local l = GV.Options(slot, GV.Floor(Q.player.level or 1), Q.player.level or 1, nil, role, true)
  local n, top = 1, 0
  for _, x in ipairs(l) do
    top = max(top, x.score)
    if x.id ~= id and x.score > score + 0.05 then n = n + 1 end
  end
  return n, max(top, score)
end
-- the suffix a listed item is counted with, as stats: "+3 Strength, +3 Stamina"
function GV.SuffixText(x)
  if not x.suffix then return nil end
  local t, keys = {}, {}
  for k in pairs(suffix(x.suffix)) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local u = suffix(x.suffix)[k]
    local v = u and floor(u * x.e.p / 10000) / (G.PCT[k] or 1) or 0
    if v ~= 0 then t[#t + 1] = "+" .. G.StatText(k, v) .. " " .. L[G.STAT_NAMES[k] or k] end
  end
  return #t > 0 and table.concat(t, ", ") or nil
end
Q:On("QC_FACTION_CHANGED", function() readFor = nil end)

-- ------------------------------------------------------------------ random enchantments ("of the Bear")
-- (user 2026-12-23: "not showing which enchantment is best for me based on what is available")
-- the item with a suffix as a link: the game names it and shows its stats (the suffix is one of the link's bonus ids)
function GV.SuffixLink(id, sid) return sid and ("item:%d::::::::%d::::1:%d"):format(id, Q.player.level or 60, sid) or nil end
local sufName
-- "of the Bear": in the game's own words, else the English one; nil: not known (yet)
function GV.SuffixName(id, sid)
  local base, full = Q.GetItemInfo(id), Q.GetItemInfo(GV.SuffixLink(id, sid))
  if base and full and full ~= base then
    local a, b = full:find(base, 1, true)
    if a then
      local t = (full:sub(1, a - 1) .. " " .. full:sub(b + 1)):gsub("^%s+", ""):gsub("%s+$", "")
      if t ~= "" then return t end
    end
  end
  if (GetLocale and GetLocale() or "enUS"):sub(1, 2) ~= "en" then return nil end
  if not sufName then
    sufName = {}
    for name, ids in pairs(GL.SUFNAMES or {}) do for n in ids:gmatch("%d+") do sufName[tonumber(n)] = name end end
  end
  return sufName[sid]
end
-- a listed item's name with the suffix it is counted with
function GV.FullName(x, name)
  if not x.suffix then return name end
  local base, full = Q.GetItemInfo(x.id), Q.GetItemInfo(GV.SuffixLink(x.id, x.suffix))
  if full and full ~= base then return full end
  local s = GV.SuffixName(x.id, x.suffix)
  return s and name .. " " .. s or name
end
-- what a suffix adds to an item's score (as the score itself counts: a lighter armor type a little less, but not its hit, expertise and Defense)
local WHOLE = { HIT = true, EXP = true, DEF = true }
local function adds(e, sid, w, f)
  local v = 0
  for k, u in pairs(suffix(sid)) do v = v + floor(u * e.p / 10000) / (G.PCT[k] or 1) * (w[k] or 0) * (WHOLE[k] and 1 or f) end
  return v
end
-- every suffix a listed item can have, best for your spec first: { { id, text, score, price }, ... }; price: the lowest at the
-- last look at the auction house, nil when none was up. 2nd: was the item up at all (nil: nobody has looked)
function GV.Suffixes(x)
  -- (kept until the next scan)
  local at, house = Q.ProfGuide.LastScan()
  local mark = tostring(house) .. ":" .. tostring(at) .. ":" .. (GV.sales or 0)
  if x.sufs and x.sufsAt == mark then return x.sufs, x.sufsUp end
  local out = {}
  if not (x.suffix and x.e and x.e.set) then return out, nil end
  -- (as the item's own score counts them)
  local w, f = G:Weights(x.role or GG.Role()), G.ArmorFactor(x.e.it)
  local best0 = adds(x.e, x.suffix, w, f)
  local up, looked = nil, nil
  if GV.OnSale then up, looked = GV.OnSale(x.id) end
  local seen = {}
  for _, sid in ipairs(sufSet(x.e.set)) do
    local v = adds(x.e, sid, w, f)
    local text = GV.SuffixText({ suffix = sid, e = x.e })
    local price = up and up[sid] or nil
    -- (several with the same stats, like the five "of ... Protection": one line, the cheapest that was up, by its own name)
    local o = text and seen[text]
    if o then
      if price and (not o.price or price < o.price or price == o.price and sid == x.suffix) or not o.price and sid == x.suffix then o.id, o.price = sid, price end
    elseif text then
      o = { id = sid, text = text, v = v, price = price, score = x.score + v - best0 }
      seen[text] = o
      out[#out + 1] = o
    end
  end
  table.sort(out, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.id < b.id end)
  local any
  if looked then any = next(up or {}) ~= nil end
  x.sufs, x.sufsUp, x.sufsAt = out, any, mark
  return out, any
end
-- the best one that was up for sale, within what you want to spend: 1st: { id, price, score } (nil: none), 2nd: is that the one the item is
-- listed with (only what was up is looked at: every item of the lists asks this)
function GV.BestOnSale(x, role)
  if not (x.suffix and x.e and x.e.set) then return nil end
  local up = GV.OnSale(x.id)
  if not up or not next(up) then return nil end
  local cap = Q.GearBudget.On() and Q.GearBudget.Cap() or nil
  role = role or x.role or GG.Role()
  -- (kept until the next scan - a new list then - or another limit)
  local c = x.bos
  if c and c.up == up and c.cap == cap and c.role == role then return c.o, c.same end
  c = { up = up, cap = cap, role = role }
  x.bos = c
  local w, f = G:Weights(role), G.ArmorFactor(x.e.it)
  local id, v, price
  for _, sid in ipairs(sufSet(x.e.set)) do
    local p = up[sid]
    if p and (not cap or p <= cap) then
      local n = adds(x.e, sid, w, f)
      -- (worth the same: the cheaper one, then the one it's listed with)
      if not id or n > v + 1e-9 or n > v - 1e-9 and (p < price or p == price and sid == x.suffix) then id, v, price = sid, n, p end
    end
  end
  if not id then return nil end
  c.o, c.same = { id = id, price = price, score = x.score + v - adds(x.e, x.suffix, w, f) }, id == x.suffix
  return c.o, c.same
end

-- (the lists are read a while after you log in, out of a fight, instead of at the first item you point at)
local early
local function read()
  if not early or not (GV.On() and Q.player and Q.player.classID) or InCombatLockdown and InCombatLockdown() then return end
  early = nil
  GV.Item(1)
end
Q:On("PLAYER_LOGIN", function() early = true; Q.After(12, read) end)
Q:On("PLAYER_REGEN_ENABLED", read)
