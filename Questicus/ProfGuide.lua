-- Questicus profession guides: from your skill now to 300, step by step, in two ways (user 2026-12-22: "Full comprehensive
-- profession guides using guides online, two methods of doing it step by step, each step for mats should offer farm or
-- buying methods, can work in conjunction with eyekneed for shopping list and the farm routes."; his choice: Fast =
-- fewest crafts, Cheap = least money for materials; every material can be bought or farmed in both).
-- The steps are worked out here from ForeverDB's recipes (what turns yellow / green / grey when, reagents, trainers, recipe
-- vendors) and prices (EyeKneed's and Auctionator's auction prices, vendors, else an estimate), checked against
-- Wowhead's and other published WoW Forever guides. EyeKneed does the shopping list and the farm routes.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local PG = {}
Q.ProfGuide = PG

PG.CRAFTS = { 171, 164, 333, 202, 165, 197, 185, 129 }
PG.GATHER = { 182, 186, 393, 356 }
-- (nothing to craft in these: no materials, no ways to choose from)
function PG.IsGather(line) for _, l in ipairs(PG.GATHER) do if l == line then return true end end return false end
local NAME = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism",
  [185] = "Cooking", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [356] = "Fishing", [393] = "Skinning" }
PG.NAME = NAME
local RANK = { "Apprentice", "Journeyman", "Expert", "Artisan" }
-- made once a day or so: no good for skill, nor is anything that takes what they make (Mooncloth, Cured Rugged Hide)
-- (Refined Deeprock Salt too, which it takes) and Arcanite
local SLOW = { [14342] = true, [15407] = true, [15409] = true, [12360] = true }
-- hard to come by, whatever their item level says: what one is worth about, in copper, while no auction price is known
local SCARCE = { [7076] = 30000, [7078] = 30000, [7080] = 30000, [7082] = 40000, [12803] = 30000, [12808] = 30000, [8153] = 8000, [10286] = 8000,
  [6471] = 4000, [5500] = 3000, [7067] = 2500, [7068] = 4000, [7069] = 4000, [7070] = 2500, [213370] = 8000, [249726] = 15000, [12360] = 300000, [16206] = 300000 }
-- vendors you have to do something for first: what the step says (Magnus Frostwake)
local HIDDEN = { [11278] = "Only seen while you wear the Spectral Essence trinket, from the quests that end with Kirtonos in Scholomance." }
PG.HIDDEN = HIDDEN
-- the skill trainers really ask for in WoW Forever, read off their own lists (trainers visited until 2026-12-26, and Simon Tanner's in ticket
-- T-0042): only where SkillAt below would say something else
local LIVE = {
  [20649] = 125, [20648] = 75,
  -- (Leatherworking and Tailoring as Warcraft Wiki lists them for WoW Forever, read 2026-12-26; the 30 we have from trainers themselves are the same there)
  [2159] = 50, [2160] = 35, [2162] = 40, [2165] = 75, [2166] = 95, [2167] = 75, [2168] = 85, [2396] = 40, [2964] = 55, [3756] = 40,
  [3757] = 50, [3761] = 60, [3763] = 55, [3764] = 120, [3766] = 100, [3768] = 105, [3770] = 110, [3774] = 135, [3776] = 155, [3817] = 75,
  [3865] = 140, [6661] = 165, [7135] = 90, [7151] = 150, [7156] = 165, [8766] = 140, [8770] = 155, [8774] = 145, [8791] = 150,
  [8799] = 160, [8804] = 175, [9068] = 70, [9074] = 95, [9145] = 100, [9196] = 150, [9198] = 155, [9201] = 160, [9206] = 170,
  [10482] = 175, [10487] = 175, [10499] = 180, [10507] = 180, [10518] = 185, [10548] = 205, [10552] = 205, [10556] = 210, [10558] = 210,
  [10619] = 225, [12050] = 175, [12052] = 175, [12053] = 180, [12055] = 180, [12061] = 180, [12065] = 190, [12067] = 190, [12069] = 190,
  [12070] = 190, [12071] = 190, [12072] = 190, [12073] = 190, [12074] = 190, [12076] = 195, [12077] = 195, [12079] = 195, [12082] = 200,
  [12088] = 200, [12092] = 205, [14930] = 200, [14932] = 200, [18401] = 205, [18402] = 210, [19047] = 225, [19058] = 225, [20650] = 175,
  [22331] = 225,
  [1249630] = 40, [1249633] = 40, [1229737] = 20, [7771] = 70, [1249634] = 120, [1244432] = 55, [1244433] = 110, [2161] = 50, [3759] = 50,
  [3760] = 125, [3780] = 125, [3818] = 125, [9065] = 45, [9193] = 125, [9194] = 125, [2386] = 40, [2395] = 40, [2399] = 60, [2401] = 70,
  [3813] = 125, [3839] = 100, [3842] = 45, [3843] = 60, [3845] = 55, [3848] = 85, [3850] = 85, [3852] = 105, [3855] = 100, [3859] = 125,
  [3866] = 85, [6690] = 110, [8467] = 85, [8758] = 115, [8760] = 120, [12046] = 50, [1257426] = 150, [1257427] = 150, [1257428] = 150,
  [1257429] = 150, [1257430] = 150, [1257431] = 150,
  -- (Blacksmithing, and Alchemy's Elixir of Lesser Fortitude: Warcraft Wiki's WoW Forever lists, read 2026-12-27; three published ways use them as early.
  -- The client's own table has higher ones for nine of them. For the two sharpening stones those are above grey, so they can't be right; the other
  -- seven follow the wiki, Rough Bronze Leggings and Patterned Bronze Bracers also the published ways. A trainer you visit has the last word)
  [2661] = 30, [2662] = 15, [2664] = 65, [2665] = 40, [2666] = 45, [2668] = 80, [2670] = 80, [2672] = 95, [2674] = 100, [2675] = 120,
  [2739] = 25, [2740] = 85, [2741] = 90, [2742] = 95, [3292] = 70, [3293] = 30, [3294] = 45, [3296] = 105, [3323] = 35, [3324] = 35,
  [3328] = 85, [3331] = 105, [3333] = 110, [3491] = 80, [3501] = 140, [3502] = 145, [3506] = 130, [3508] = 155, [6517] = 85, [7223] = 160,
  [7408] = 40, [7817] = 70, [7818] = 75, [8880] = 25, [9916] = 175, [9926] = 180, [9928] = 180, [9931] = 185, [9935] = 190, [9954] = 200,
  [9959] = 205, [9961] = 205, [9968] = 210, [9974] = 220, [9983] = 25, [9985] = 100, [9986] = 105, [9987] = 110, [9993] = 185, [10001] = 205,
  [14379] = 125, [14380] = 175, [15972] = 155, [16639] = 225, [16640] = 225, [16641] = 225,
  [3450] = 165 }
local USELESS = { [3117] = true }
local COOLDOWN = { [18560] = true, [19566] = true }
local function side() local f = Q.player.faction; return (f == "H" or f == "Horde") and "H" or "A" end
-- an NPC of your side, or of both
local function mine(npc)
  local s = D.db.nfac and D.db.nfac[npc]
  return s == nil or s == side() or s == "AH"
end
PG.Ours = mine
-- ... and friendly for sure: some who "teach" are on nobody's list (a Moonrage Tailor in Silverpine, a mob; Meilosh in the Timbermaw tunnel,
-- who wants a standing first): nobody is sent to them to learn
local function friend(npc) return mine(npc) and (not D.db.nfac or D.db.nfac[npc] ~= nil) end

-- ------------------------------------------------------------------ prices (copper for one)
local priceOf, vendorOf = {}, {}
function PG.Forget() PG.freshAt = (PG.freshAt or 0) + 1; if PG.ForgetTrainers then PG.ForgetTrainers() end wipe(priceOf); wipe(vendorOf); PG.route = nil end
-- has an NPC a spot out in the world? (a dungeon's points are its entrance, marked .dungeon; one inside a dungeon, or one nobody has seen yet, is no place to send you)
local spotOf = {}
local function reachable(npc)
  local v = spotOf[npc]
  if v == nil then
    v = false
    for _, p in ipairs(D:Points("c" .. npc)) do if D.Open(p) then v = true; break end end
    spotOf[npc] = v
  end
  return v
end
PG.Reachable = reachable
-- the vendor who sells it for the least: price, npc. Things that are nearly always there (thread, dye, vials ...)
function PG.Vendor(item)
  local v = vendorOf[item]
  if v == nil then
    v = false
    for _, npc in ipairs(D:Sellers(item)) do
      local n = type(npc) == "number" and D.db.npc[npc]
      if n and mine(npc) and reachable(npc) and not tostring(n[2] or ""):find("Quartermaster", 1, true) then
        local lim = D.db.vlim and D.db.vlim[npc] and D.db.vlim[npc][item]
        local p = D.db.vp and D.db.vp[npc] and D.db.vp[npc][item]
        local c = p and p[1] and p[1] / math.max(1, p[2] or 1) or (D.db.iprice and D.db.iprice[item] and D.db.iprice[item][1])
        if c and c > 0 then
          local e = { c, npc, lim ~= nil or Q.Events ~= nil and Q.Events.Away(npc), lim ~= nil }
          if not v or (v[3] and not e[3]) or (v[3] == e[3] and c < v[1]) then v = e end
        end
      end
    end
    vendorOf[item] = v
  end
  -- (3rd: not to be counted on, 4th: because he has only a few)
  if v then return v[1], v[2], v[3], v[4] end
end
-- everybody of your side who sells it: with enough of it, and those with only a few (no = { [npc] = true }: without these)
function PG.Sellers(item, n, no)
  local lots, few = {}, {}
  for _, npc in ipairs(D:Sellers(item)) do
    local r = D.db.npc[npc]
    if r and not (no and no[npc]) and mine(npc) and reachable(npc) and not HIDDEN[npc] and not tostring(r[2] or ""):find("Quartermaster", 1, true) then
      local lim = D.db.vlim and D.db.vlim[npc] and D.db.vlim[npc][item]
      local has = type(lim) == "table" and tonumber(lim[1]) or nil
      local t = (lim and (has or 1) < (n or 1) or Q.Events and Q.Events.Away(npc)) and few or lots
      t[#t + 1] = npc
    end
  end
  return lots, few
end
-- the nearest one of your side who sells it and has enough of it (a few in stock, or somebody who only comes with an event: only when there is
-- nobody else; a reputation the item needs is for the caller to say): npc, spot, seconds
function PG.Seller(item, n)
  local lots, few = PG.Sellers(item, n)
  for _, l in ipairs({ lots, few }) do for i, npc in ipairs(l) do l[i] = "c" .. npc end end
  local P = Q.Planner
  local function pick(l) return P.NearestOf(l, D.Open) end
  local p, k, t = pick(lots)
  if not p then p, k, t = pick(few) end
  -- (only somebody you have to do something for first, or a quartermaster)
  if not p then local _, npc = PG.Vendor(item); if npc then p, k, t = pick({ "c" .. npc }) end end
  if p then return tonumber(k:sub(2)), p, t end
end
-- (your own auction house when it was read: not another realm's or the other side's price)
local function auction(item)
  local _, key = PG.LastScan()
  local h = key and _G.EyeKneedCollect.ah[key]
  local s = h and type(h.items) == "table" and h.items[item]
  local m = type(s) == "table" and tonumber(s.min)
  if m and m > 0 then return m end
  local E = _G.EyeKneed
  if E and E.Prices and E.Prices.Get then
    local ok, p = pcall(E.Prices.Get, item)
    local n = ok and (type(p) == "number" and p or type(p) == "table" and (tonumber(p.unit) or tonumber(p.min) or tonumber(p.price) or tonumber(p[1])))
    if n and n > 0 then return n end
  end
  local A = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  if A and A.GetAuctionPriceByItemID then
    local ok, p = pcall(A.GetAuctionPriceByItemID, "Questicus", item)
    if ok and type(p) == "number" and p > 0 then return p end
  end
end
-- when the auction house of your side was last read as a whole (EyeKneed does it when you open one); nil: not yet
function PG.LastScan()
  local ah = _G.EyeKneedCollect
  ah = type(ah) == "table" and ah.ah
  local realm, side = GetRealmName and GetRealmName(), UnitFactionGroup and UnitFactionGroup("player")
  if Q.Secret(realm) or Q.Secret(side) then return nil end
  local at, key
  for k, h in pairs(type(ah) == "table" and ah or {}) do
    if type(h) == "table" and type(h.scanned) == "number" and h.side == side and (h.realm == nil or realm == nil or h.realm == realm) and (not at or h.scanned > at) then at, key = h.scanned, k end
  end
  return at, key
end
function PG.When(t) return date and date("%Y-%m-%d %H:%M", t) or tostring(t) end
-- is it for sale there: copper, when it was seen last (nil: not known). Only what stood there in the last week: a pattern that is a step of your
-- guide has to be one you can really buy (nor for more than PG.DEAR: somebody's fancy price is no step either, see PG.Learn)
PG.FRESH, PG.DEAR = 7 * 86400, 250 * 10000
local function clock() return GetServerTime and GetServerTime() or time and time() or 0 end
function PG.OnSale(item)
  local at, key = PG.LastScan()
  local now = clock()
  if at and now - at <= PG.FRESH then
    local h = _G.EyeKneedCollect.ah[key]
    local s = type(h.items) == "table" and h.items[item]
    local m = type(s) == "table" and tonumber(s.min)
    if m and m > 0 then return m, tonumber(s.t) or at end
    return nil
  end
  local A = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  if A and A.GetAuctionPriceByItemID and A.GetAuctionAgeByItemID then
    local ok, p = pcall(A.GetAuctionPriceByItemID, "Questicus", item)
    local ok2, days = pcall(A.GetAuctionAgeByItemID, "Questicus", item)
    if ok and ok2 and type(p) == "number" and p > 0 and type(days) == "number" and days * 86400 <= PG.FRESH then return p, now - days * 86400 end
  end
end
-- did anybody read it in the last week?
function PG.Scanned()
  local at = PG.LastScan()
  if at and clock() - at <= PG.FRESH then return true end
  -- (Auctionator is there before it has read anything: does it know what linen, wool, copper or light leather cost?)
  for _, it in ipairs({ 2589, 2592, 2770, 2318 }) do if PG.OnSale(it) then return true end end
  return false
end
-- (a fresh scan: every price is looked up again)
Q:On("QC_READY", function()
  local function fresh()
    PG.Forget()
    if Q.GearGuide and Q.GearGuide.Rescan then Q.GearGuide.Rescan(); Q.GearGuide.Refresh() end
    if Q.Hub and Q.Hub.Soon then Q.Hub.Soon(0.3) end
    if Q.Hub and Q.Hub.DrawList then Q.Hub.DrawList() end
  end
  local E = _G.EyeKneed
  if type(E) == "table" and E.On and E.Prices then pcall(E.On, E, "IN_PRICES", fresh) end
  local A = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  if A and A.RegisterForDBUpdate then pcall(A.RegisterForDBUpdate, "Questicus", function() Q.Throttle("ahfresh", 1, fresh) end) end
end)
-- What you would really get for one in the auction house, or nil: nobody buys it there, or too few sell it to know. One hopeful seller's price
-- isn't what a thing is worth: worn-out gear stood there at 50 silver, and farming spiders at level 2 paid "26 gold an hour" (user 2026-12-26:
-- "I think the currency numbers are off"). Gear has to be uncommon or better, on sale at least three times, and counts ten times the vendor's price at most
PG.SELLERS, PG.TIMES = 3, 10
function PG.Worth(item)
  local p, how = PG.Price(item)
  if how ~= "auction" then return nil end
  local r = D:Item(item)
  if not r then return nil end
  local gear = r[5] == 2 or r[5] == 4
  if (r[2] or 0) < 1 or gear and r[2] < 2 then return nil end
  local _, key = PG.LastScan()
  local h = key and _G.EyeKneedCollect.ah[key]
  local s = h and type(h.items) == "table" and h.items[item]
  if type(s) == "table" and tonumber(s.min) and s.min > 0 then
    local n, many = tonumber(s.n) or 0, tonumber(s.qty) or 0
    -- (two with a few stacks of herbs or ore are a price too)
    if n < PG.SELLERS and (gear or n < 2 or many < 10) then return nil end
  elseif gear or h then return nil end             -- (a whole scan without it: nobody sells it)
  local v = D.db.iprice and D.db.iprice[item] and tonumber(D.db.iprice[item][2]) or 0
  if gear then if v <= 0 then return nil end p = math.min(p, v * PG.TIMES) end
  -- (Auctionator's price says nothing about how many ask it)
  if type(s) ~= "table" and v > 0 then p = math.min(p, v * 50) end
  return p
end
local firstUse
-- copper for one, and how it's known: "vendor", "auction", "guess"
function PG.Price(item)
  local e = priceOf[item]
  if not e then
    local v, _, limited = PG.Vendor(item)
    local a = auction(item)
    if v and not limited and (not a or v <= a) then e = { v, "vendor" }
    elseif a then e = { a, "auction" }
    else
      -- (no price seen: some four times what a vendor gives for it, more for rare things)
      local rec = D:Item(item) or {}
      local sell = D.db.iprice and D.db.iprice[item] and tonumber(D.db.iprice[item][2]) or 0
      local lv = rec[4] or 10
      -- (scales, feathers, sacs have item level 1: as much as the first recipe that takes them says)
      if lv < 5 then
        if not firstUse then
          firstUse = {}
          for _, r in pairs(D.db.recipe or {}) do
            for it in pairs(type(r) == "table" and type(r.re) == "table" and r.re or {}) do firstUse[it] = math.min(firstUse[it] or 999, r.y or 999) end
          end
        end
        local u = firstUse[item]
        if u and u < 999 then lv = math.max(lv, u / 5) end
      end
      local n = SCARCE[item] or ((rec[2] or 1) >= 4 and lv * 5000 or (rec[2] or 1) == 3 and lv * 800 or (rec[2] or 1) == 2 and math.max(sell * 4, lv * 60)
        or math.max(sell * 2, lv * 8))
      e = { n, "guess" }
    end
    priceOf[item] = e
  end
  return e[1], e[2]
end

-- ------------------------------------------------------------------ recipes
-- (IsPlayerSpell, or the profession window said so when it was open)
local function known(spell)
  if Q.char and type(Q.char.profKnown) == "table" and Q.char.profKnown[spell] then return true end
  if IsPlayerSpell then
    local ok, v = pcall(IsPlayerSpell, spell)
    if ok and not Q.Secret(v) and v then return true end
  end
  return false
end
PG.Known = known
-- what a trainer said it takes: one you visited (Record.lua) or somebody else did (ForeverDB), by the recipe's name
local seenAt = {}
local function live(spell, r)
  local v = seenAt[spell]
  if v == nil then
    v = false
    local own = type(_G.QuesticusCollect) == "table" and type(_G.QuesticusCollect.trn) == "table" and _G.QuesticusCollect.trn or {}
    local name, prof = PG.RecipeName(spell, r), NAME[r.s]
    for k = 1, prof and name and 2 or 0 do
      for _, e in pairs(k == 1 and own or D.db.trn or {}) do
        local l = type(e) == "table" and (type(e.s) == "table" and e.s or k == 2 and e) or nil
        local x = l and l[name]
        if type(x) == "table" and (x[3] == prof or x[3] == L[prof]) and (tonumber(x[4]) or 0) > 0 then v = math.max(v or 0, tonumber(x[4])) end
      end
      if v then break end
    end
    v = v or LIVE[spell] or false
    seenAt[spell] = v
  end
  return v or nil
end
-- one the game gives you with the profession itself ("acquire method" 1)
local function given(r, spell)
  for _, a in ipairs(spell and D.db.sla and D.db.sla[spell] or {}) do if a[1] == r.s and a[5] == 1 then return true end end
  return false
end
-- the skill you can learn a recipe at: never earlier than it's true (ticket T-0042: Heavy Leather from 120 on, its trainer wants 125).
-- ForeverDB still has Classic's number for many: WoW Forever teaches Tailoring and Leatherworking some 25 points earlier (20 to 30 on every list
-- seen, so 20 is what counts on), and nothing later than it turns yellow. New recipes nobody has a number for: when they turn yellow
-- (the client's own minimum and the recipe item's count when there are any)
-- ForeverDB has the numbers of the lists it knows since 2026.12.26.338 (our request R-19; they are in LIVE or in its own lists, so none is
-- lowered twice), the others are still Classic's, but never above yellow: such a cut one is 10 to 25 too high, so 10 are taken off, not 20
-- (r.k: the number is a trainer's own or the wiki's for WoW: Forever - nothing comes off it. ForeverDB's request R-16)
local function classic() local h = D.db.recipe and D.db.recipe[20649]; return h and (h.l or 0) >= 150 or false end
local function at(r, spell)
  local l, y = r.l or 1, r.y or 0
  local said = spell and live(spell, r)
  if said then return said end
  if (r.s == 165 or r.s == 197) and r.t and not r.k and l >= 65 and spell and spell < 400000 then l = l - ((classic() or l < y) and 20 or 10) end
  if y > 0 and l > y then l = y end
  if l <= 1 and y > 10 and not r.t and not r.i and not given(r, spell) then l = y end
  for _, a in ipairs(spell and D.db.sla and D.db.sla[spell] or {}) do if a[1] == r.s and type(a[2]) == "number" then l = math.max(l, a[2]) end end
  if spell and not known(spell) and not r.t then
    local need
    for _, it in ipairs(r.i or {}) do local rec = D:Item(it); local n = rec and rec[11] or 0; need = need and math.min(need, n) or n end
    l = math.max(l, need or 0)
  end
  return l
end
function PG.SkillAt(spell, r) return at(r, spell) end
-- (a trainer's list was just read: what it says counts from now on)
Q:On("TRAINER_CLOSED", function() wipe(seenAt); PG.route = nil end)
-- the average number of skill points a craft gives (orange always; what published WoW Forever craft counts come to)
local function chance(r, s)
  if s < (r.y or 0) then return 1 elseif s < (r.g or 0) then return 0.75 elseif s < (r.r or 0) then return 0.45 end
  return 0
end
PG.Chance = chance
-- (not one who only teaches a specialization you don't have - Gnomish, Goblin, Armorsmith ... - nor one in a dungeon)
local function teaches(npc)
  local tr = D.db.trainer and D.db.trainer[npc]
  local need = tr and tonumber(tr.need) or 0
  return friend(npc) and (need == 0 or known(need)) and reachable(npc)
end
local function teachers(r)
  for _, npc in ipairs(r.t or {}) do if teaches(npc) then return true end end
  return false
end
-- everybody who teaches you a recipe: { "c123", ... }
function PG.TrainerKeys(r)
  local keys = {}
  for _, npc in ipairs(r and r.t or {}) do if teaches(npc) then keys[#keys + 1] = "c" .. npc end end
  return keys
end
-- the one who is the quickest to reach: npc, spot. Kept for a while (every step of the page asks; most have the same trainers);
-- again = looked up anew
local trainerAt = {}
function PG.ForgetTrainers() wipe(trainerAt) end
function PG.Trainer(spell, again)
  local keys = PG.TrainerKeys(D.db.recipe and D.db.recipe[spell])
  if not keys[1] then return nil end
  local id = table.concat(keys, ",")
  local now = GetTime and GetTime() or 0
  local e = trainerAt[id]
  if again or not e or now - e.t > 15 then
    local p, k = Q.Planner.NearestOf(keys, function(q) return D.Open(q) and D:MapPos(q) ~= nil end)
    e = { t = now, p = p, npc = k and tonumber(k:sub(2)) or nil }
    trainerAt[id] = e
  end
  return e.npc, e.p
end
-- "Name, Zone"
function PG.TrainerText(spell)
  local npc, p = PG.Trainer(spell)
  if not npc then return nil end
  local m = D:MapPos(p)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return D:Name("c" .. npc) .. (info and info.name and (", " .. info.name) or "")
end
-- how a step's recipe is learned, in words; nil when you know it
function PG.LearnText(st)
  if known(st.spell) then return nil end
  if st.how == "vendor" then
    if PG.InBags(st.item) > 0 then return L["The recipe is in your bags: use it to learn it."] end
    return L("recipe: %s", PG.VendorText(st))
  end
  if st.how == "auction" then
    if PG.InBags(st.item) > 0 then return L["The recipe is in your bags: use it to learn it."] end
    return L("recipe: auction house, about %s", PG.Coin(PG.OnSale(st.item) or st.cost or 0))
  end
  if st.how ~= "trainer" then return nil end
  local who = PG.TrainerText(st.spell)
  return who and L("learn it from %s", who) or L["learn it from a trainer"]
end
-- a recipe item you could learn from: none that needs a standing with someone first (that is no step of a guide)
local function free(it) local rec = D:Item(it); return not (rec and (rec[13] or 0) > 0 and (rec[14] or 0) > 0) end
-- (one in your bags: once you have that standing)
local function usable(it) local rec = D:Item(it); return free(it) or Q.Farm ~= nil and Q.Farm.ToGo ~= nil and Q.Farm.ToGo(rec[13], rec[14]) <= 0 end
-- how you'd learn it: "known", "trainer", "vendor" (+ recipe item, its price), "auction" (the same: somebody sells it there, or it's in your
-- bags already - for nothing then) or nil
function PG.Learn(spell, r)
  if known(spell) then return "known" end
  if r.t and teachers(r) then return "trainer" end
  for _, it in ipairs(r.i or {}) do
    local c, npc, _, lim = PG.Vendor(it)
    if c and free(it) then return "vendor", it, c, npc, lim end
  end
  -- (user 2026-12-27, on the comparison with other guides: patterns from the auction house as steps)
  local low, one
  for _, it in ipairs(not r.t and r.i or {}) do
    local p = PG.InBags(it) > 0 and usable(it) and 0 or free(it) and PG.OnSale(it) or nil
    if p and p <= PG.DEAR and (not low or p < low) then low, one = p, it end
  end
  if one then return "auction", one, low end
  if not r.t and not r.i and given(r, spell) then return "known" end
end
local bySkill
-- every recipe of a profession you could use: { spell, r, how, item, cost, name, crafts, parts }
local function recipes(line)
  if not bySkill then
    bySkill = {}
    for spell, r in pairs(D.db.recipe or {}) do
      if type(r) == "table" and r.s then bySkill[r.s] = bySkill[r.s] or {}; table.insert(bySkill[r.s], spell) end
    end
    for _, l in pairs(bySkill) do table.sort(l) end
  end
  return bySkill[line] or {}
end
-- the recipe that makes a reagent within the same profession (bolts, bars, stones ...)
local makes = {}
local function maker(line, item)
  local m = makes[line]
  if not m then
    m = {}
    for _, spell in ipairs(recipes(line)) do
      local r = D.db.recipe[spell]
      -- (leather isn't made of scraps when it comes off the animal)
      if r.m and not m[r.m] and not (D.db.skin and D.db.skin[r.m]) and (r.r or 0) > 0 then
        -- (nor are parts planned with a pattern nobody has yet)
        local how = PG.Learn(spell, r)
        if how and how ~= "auction" then m[r.m] = spell end
      end
    end
    makes[line] = m
  end
  return m[item]
end
PG.Maker = maker
function PG.RecipeName(spell, r)
  if r.m then return D:Name("i" .. r.m) end
  local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell) or (GetSpellInfo and GetSpellInfo(spell))
  return type(n) == "string" and n or ("recipe " .. spell)
end

-- can its reagents be had like any others? Not slow ones, nor rare ones (blue and up: Black Lotus, Arcanite ...)
local function common(r)
  for item in pairs(r.re) do
    local rec = D:Item(item)
    if SLOW[item] or (rec and (rec[2] or 1) >= 3) or item == 13468 then return false end
  end
  return true
end

-- one craft of a recipe at skill s, its parts made first: money, crafts in all, skill points in all (average), how many
-- materials that is, the money that is only guessed
local function unit(line, r, s, depth)
  local cost, crafts, gain, mats, guess = 0, 1, chance(r, s), 0, 0
  for item, n in pairs(type(r.re) == "table" and r.re or {}) do
    local mk = depth < 3 and maker(line, item)
    local mr = mk and D.db.recipe[mk]
    if mr and at(mr, mk) > s then
      return cost, crafts, 0, 0, 0           -- (its part can't be made yet: this recipe comes later)
    elseif mr then
      local c, k, g, m, q = unit(line, mr, s, depth + 1)
      cost, crafts, gain, mats, guess = cost + c * n, crafts + k * n, gain + g * n, mats + m * n, guess + q * n
    else
      local buy, how = PG.Price(item)
      cost, mats = cost + buy * n, mats + n
      if how == "guess" then guess = guess + buy * n end
    end
  end
  return cost, crafts, gain, mats, guess
end

-- the way from skill `from` to `to`: method "fast" (fewest crafts) or "cheap" (least money). A step = one recipe for a
-- stretch of skill; changing recipe costs a little (a trainer) or more (a vendor trip and the recipe's price), so the
-- way isn't a new recipe every two points. { { spell, r, from, to, crafts, how, item, cost, npc }, ... }, money
-- (field(): every recipe that could be used on the way, worked out once; way(): the best way with them. skip: true = without the auction
-- house's recipes, or { [spell] = true }: without these)
local function field(line, from, to, method)
  local list, act = {}, {}
  for _, spell in ipairs(recipes(line)) do
    local r = D.db.recipe[spell]
    if r.y and r.r and not COOLDOWN[spell] and not USELESS[spell] and type(r.re) == "table" and next(r.re) and common(r) and r.r > from and at(r, spell) < to then
      local how, item, cost, npc, lim = PG.Learn(spell, r)
      local nm = how and PG.RecipeName(spell, r) or ""
      if how and not nm:find("^Transmute") and not (line == 171 and nm:find(" Bar$")) then
        local sw = how == "auction" and (method == "fast" and 9 + cost / 2e4 or cost + 2500) or how == "vendor" and (method == "fast" and 9 + (lim and 6 or 0) + (HIDDEN[npc] and 20 or 0) or (cost + 2500 + (HIDDEN[npc] and 50000 or 0))) or how == "trainer" and (method == "fast" and 3 or 200) or 0
        list[#list + 1] = { spell = spell, r = r, how = how, item = item, cost = cost, npc = npc, switch = sw, at = at(r, spell), v = {}, u = {} }
      end
    end
  end
  -- (for each skill point: who can be used there and gives something)
  for s = from, to - 1 do
    local a = {}
    for k, e in ipairs(list) do
      if e.at <= s and s < e.r.r then
        local u = { unit(line, e.r, s, 0) }
        local cost, crafts, gain, mats = u[1], u[2], u[3], u[4]
        if gain > 0 then
          e.u[s], a[#a + 1] = u, k
          e.v[s] = (method == "fast" and (crafts + mats * 0.04 + cost / 2e5) or (cost + crafts * 2)) / gain
        end
      end
    end
    act[s] = a
  end
  return { list = list, act = act }
end
local function way(f, from, to, skip)
  local list, act, huge = f.list, f.act, math.huge
  -- best[k] = the least it takes to be at this skill having just used recipe k; back[s][k] = the one before, when it was another
  local best, back, off = {}, {}, {}
  for k, e in ipairs(list) do off[k] = e.how == "auction" and (skip == true or skip[e.spell] == true); best[k] = off[k] and huge or e.switch end
  local start = true
  for s = from, to - 1 do
    local low, lowK = huge, nil
    if not start then for _, k in ipairs(act[s - 1]) do if best[k] < low then low, lowK = best[k], k end end end
    local bk, any = nil, false
    for _, k in ipairs(act[s]) do
      if not off[k] then
        local e = list[k]
        local v, change = e.v[s], low + e.switch
        -- (only somebody who gave a point just before is "still" used)
        local stay = (start or e.v[s - 1]) and best[k] or huge
        if start or stay <= change then best[k] = stay + v else best[k], bk = change + v, bk or {}; bk[k] = lowK end
        any = true
      end
    end
    if not any then to = s; break end      -- (nothing gives skill from here with recipes you can get)
    back[s], start = bk, false
  end
  local k, low = nil, math.huge
  for _, i in ipairs(act[to - 1] or {}) do if best[i] < low then k, low = i, best[i] end end
  local pick = {}
  for s = to - 1, from, -1 do
    pick[s] = k
    k = back[s] and back[s][k] or k
  end
  local steps, money, all, guess = {}, 0, 0, 0
  for s = from, to - 1 do
    local e = list[pick[s]]
    if not e then break end
    local u = e.u[s]
    local cost, crafts, gain, gs = u[1], u[2], u[3], u[5]
    all, guess = all + crafts / gain, guess + gs / gain
    local last = steps[#steps]
    if not last or last.spell ~= e.spell then
      last = { spell = e.spell, r = e.r, from = s, to = s, n = 0, how = e.how, item = e.item, cost = e.cost, npc = e.npc }
      steps[#steps + 1] = last
    end
    last.to = s + 1
    last.n = last.n + 1 / gain
    money = money + cost / gain
  end
  local paid = {}
  for _, st in ipairs(steps) do
    st.crafts = math.max(1, math.ceil(st.n - 0.01))
    -- (a recipe is bought once, also when the way comes back to it)
    if (st.how == "vendor" or st.how == "auction") and not paid[st.spell] then money = money + (st.cost or 0) end
    paid[st.spell] = true
  end
  return { steps, money, to, math.ceil(all), money > 0 and guess / money or 0, exact = all }
end
-- what a way takes, as the method counts, and how many recipes it buys in the auction house
local function counts(w, method) return method == "fast" and w.exact + w[2] / 2e5 or w[2] end
local function buys(w)
  local n, had = 0, {}
  for _, st in ipairs(w[1]) do if st.how == "auction" and (st.cost or 0) > 0 and not had[st.spell] then had[st.spell] = true; n = n + 1 end end
  return n
end
-- does way a really gain something over way b? It gets further, or - by what the method counts - it saves enough to be worth a trip
local function gains(a, b, method)
  if a[3] ~= b[3] then return a[3] > b[3] end
  local x, y = counts(a, method), counts(b, method)
  return x + (method == "fast" and 3 or math.max(500, y * 0.01)) < y
end
-- (recipes from the auction house are in it when they gain something, each of them for itself)
function PG.Route(line, from, to, method)
  local f = field(line, from, to, method)
  local plain = way(f, from, to, true)
  local there = false
  for _, e in ipairs(f.list) do if e.how == "auction" then there = true; break end end
  if not there then return plain[1], plain[2], plain[3], plain[4], plain[5] end
  local best, skip = way(f, from, to, {}), {}
  local seen, more = {}, true
  while more do
    more = false
    for _, st in ipairs(best[1]) do
      if st.how == "auction" and (st.cost or 0) > 0 and not seen[st.spell] then
        seen[st.spell], more = true, true
        local no = { [st.spell] = true }
        for k in pairs(skip) do no[k] = true end
        local less = way(f, from, to, no)
        -- (without it another recipe may take its place: then only when that one is no worse)
        if not gains(best, less, method) and (less[3] > best[3] or buys(less) < buys(best) or counts(less, method) <= counts(best, method)) then best, skip = less, no; break end
      end
    end
  end
  if not gains(best, plain, method) then
    -- (one that costs nothing - it's in your bags - may stay)
    if buys(best) > 0 or best[3] < plain[3] or best[2] > plain[2] then best = plain end
  end
  return best[1], best[2], best[3], best[4], best[5]
end

-- what a step takes: { { item, n, made = the recipe when you make it yourself }, ... }: its reagents; with `raw` the parts
-- you make yourself are broken down to what they're made of
-- (stock: parts you carry already, used up as they're counted)
function PG.Mats(line, st, raw, stock)
  local sum, order = {}, {}
  local function add(item, n)
    local mk = maker(line, item)
    local mr = mk and D.db.recipe[mk]
    if raw and mr and at(mr, mk) <= st.from and type(mr.re) == "table" then
      if stock then
        stock[item] = stock[item] or PG.Have(item)
        local use = math.min(stock[item], n)
        stock[item], n = stock[item] - use, n - use
        if n <= 0 then return end
      end
      for it, c in pairs(mr.re) do add(it, c * n) end
      return
    end
    if not sum[item] then sum[item] = 0; order[#order + 1] = item end
    sum[item] = sum[item] + n
  end
  for it, c in pairs(st.r.re) do add(it, c * st.crafts) end
  local out = {}
  for _, it in ipairs(order) do
    local mk = not raw and maker(line, it) or nil
    out[#out + 1] = { it, math.ceil(sum[it] - 0.01), made = mk and at(D.db.recipe[mk], mk) <= st.from and mk or nil }
  end
  table.sort(out, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  return out
end
-- everything the whole way takes, broken down, less what you carry: in the order you use it (.step: the first step it is for)
function PG.Shopping(line, steps)
  local sum, stock, first = {}, {}, {}
  for i, st in ipairs(steps) do for _, m in ipairs(PG.Mats(line, st, true, stock)) do sum[m[1]] = (sum[m[1]] or 0) + m[2]; first[m[1]] = first[m[1]] or i end end
  local out = {}
  for it, n in pairs(sum) do out[#out + 1] = { it, n, have = PG.Have(it), step = first[it] } end
  table.sort(out, function(a, b)
    if a.step ~= b.step then return a.step < b.step end
    if a[2] ~= b[2] then return a[2] > b[2] end
    return a[1] < b[1]
  end)
  return out
end
-- what one step takes, for its list: its materials, and what the parts you still have to make are made of
function PG.StepMats(line, st)
  local out, seen, used = {}, {}, {}
  local function add(m, depth)
    if seen[m[1]] then seen[m[1]][2] = seen[m[1]][2] + m[2] else
      seen[m[1]] = { m[1], m[2], made = m.made, part = depth > 0 or nil }
      out[#out + 1] = seen[m[1]]
    end
    local r = m.made and depth < 3 and D.db.recipe[m.made]
    -- (what you carry of it counts once, also when two things need it)
    local take = math.min(m[2], math.max(0, PG.Have(m[1]) - (used[m[1]] or 0)))
    used[m[1]] = (used[m[1]] or 0) + take
    local miss = m[2] - take
    if r and miss > 0 then
      local crafts = math.ceil(miss / (PG.Yield and PG.Yield(m.made) or 1))
      local list = {}
      for it, c in pairs(r.re) do list[#list + 1] = { it, c * crafts } end
      table.sort(list, function(a, b) return a[1] < b[1] end)
      for _, x in ipairs(list) do
        local mk = maker(line, x[1])
        x.made = mk and mk ~= m.made and at(D.db.recipe[mk], mk) <= st.from and mk or nil
        add(x, depth + 1)
      end
    end
  end
  for _, m in ipairs(PG.Mats(line, st)) do add(m, 0) end
  return out
end
-- does a step use this item - itself, or in a part made for it?
function PG.Uses(line, st, item)
  for _, raw in ipairs({ false, true }) do for _, m in ipairs(PG.Mats(line, st, raw)) do if m[1] == item then return true end end end
  return false
end
function PG.Have(item)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local ok, n = pcall(f or function() return 0 end, item, true)
  return ok and not Q.Secret(n) and tonumber(n) or 0
end

-- ------------------------------------------------------------------ ranks and gathering
-- Cooking, First Aid and Fishing: Expert is a book a vendor sells, Artisan a quest (no trainer teaches them)
local BOOK = { [185] = 16072, [129] = 16084, [356] = 16083 }
local QUEST = { [185] = { H = 6610, A = 6610 }, [129] = { H = 6622, A = 6624 }, [356] = { H = 6607, A = 6607 } }
-- the next rank when your skill needs one: rank number, { copper, skill, level }, nearest trainer npc, its name, book, quest
function PG.Rank(line, skill, max)
  local rank = math.floor((max + 74) / 75) + 1
  if rank > 4 then return nil end
  local want = RANK[rank]
  if rank == 3 and BOOK[line] then local c, npc = PG.Vendor(BOOK[line]); return rank, { c or 10000, 125, 0 }, PG.Seller(BOOK[line]) or npc, want, BOOK[line] end
  if rank == 4 and QUEST[line] then return rank, { 0, 225, 35 }, nil, want, nil, QUEST[line][side()] end
  local bn, need, inside
  local out = {}
  for npc, t in pairs(D.db.ptrn or {}) do
    if type(t) == "table" and t[rank] and friend(npc) and PG.Teaches(npc, line) then
      need = need or t[rank]
      if not reachable(npc) then
        -- (the only one there is may stand in a dungeon: Annora in Uldaman)
        for _, p in ipairs(D:Points("c" .. npc)) do if p.dungeon and (not inside or npc < inside) then inside = npc end end
      else
        out[#out + 1] = "c" .. npc
      end
    end
  end
  table.sort(out)
  do
    local _, k = Q.Planner.NearestOf(out, function(p) return not p.dungeon end)
    bn = k and tonumber(k:sub(2)) or inside
  end
  return rank, need or ({ nil, { 500, 50, 10 }, { 5000, 125, 20 }, { 50000, 200, 35 } })[rank], bn, want
end
-- an NPC's name, with the dungeon it stands in; a quest's name
function PG.NpcName(npc)
  local p = not reachable(npc) and D:Points("c" .. npc)[1]
  local d = p and p.dungeon and D:Dungeon(p.dungeon)
  return D:Name("c" .. npc) .. (d and d[1] and " " .. L("in %s", L[d[1]]) or "")
end
function PG.QuestName(id)
  local n = D:Name("q" .. id)
  if n == "q" .. id then
    n = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    if type(n) ~= "string" or Q.Secret(n) or n == "" then n = D.db.quest[id] and D.db.quest[id][1] or tostring(id) end
  end
  return n
end
local WORD = { [129] = "First Aid", [164] = "Blacksmith", [165] = "Leatherwork", [171] = "Alchem", [182] = "Herbal", [185] = "Cook",
  [186] = "Min", [197] = "Tailor", [202] = "Engineer", [333] = "Enchant", [356] = "Fish", [393] = "Skin" }
local teach
function PG.Teaches(npc, line)
  -- (ForeverDB lists the ranks a trainer teaches, not of what: from the recipes it teaches, else its title)
  if not teach then
    teach = {}
    for _, r in pairs(D.db.recipe or {}) do
      for _, n in ipairs(r.t or {}) do teach[n] = teach[n] or {}; teach[n][r.s] = true end
    end
  end
  if teach[npc] then return teach[npc][line] == true end
  local n = D.db.npc[npc]
  return n ~= nil and type(n[2]) == "string" and WORD[line] ~= nil and n[2]:find(WORD[line], 1, true) ~= nil
end
-- uiMaps that are one side's home lands
local HOME = { [1426] = "A", [1429] = "A", [1432] = "A", [1436] = "A", [1438] = "A", [1439] = "A", [1453] = "A", [1455] = "A", [1457] = "A",
  [1411] = "H", [1412] = "H", [1413] = "H", [1420] = "H", [1421] = "H", [1454] = "H", [1456] = "H", [1458] = "H" }
-- herbs and ores by skill: { { from, to, names, items, zones }, ... } from ForeverDB's nodes; skins by creature level
function PG.GatherSteps(line, skill)
  local out = {}
  -- (a catch can give a point wherever you fish)
  if line == 356 then return skill < 300 and { { from = skill, to = 300, fish = true } } or out end
  if line == 393 then
    for _, s in ipairs({ 1, 50, 100, 150, 200, 250 }) do
      if skill < s + 50 then
        local a, b = math.max(skill, s), s + 49
        -- (skill a creature needs: 10 a level above 10 up to level 20, 5 a level after)
        local function lv(k) if k < 100 then return math.floor(k / 10) + 10 end return math.floor(k / 5) end
        out[#out + 1] = { from = a, to = math.min(300, s + 50), low = math.max(1, lv(a) - 10), high = math.min(60, lv(a)) }
      end
    end
    return out
  end
  local k = line == 182 and "h" or "m"
  local nodes = {}
  for id, g in pairs(D.db.gnode or {}) do
    if g.k == k and g.sk and type(g.z) == "table" and g.i and g.i[1] then
      local name = D:EName("o" .. id)
      local e = nodes[name]
      if not e then e = { name = name, id = id, sk = g.sk, item = g.i[1], z = {}, n = 0 }; nodes[name] = e end
      for z, n in pairs(g.z) do e.z[z] = (e.z[z] or 0) + n; e.n = e.n + n end
    end
  end
  local s = skill
  while s < 300 do
    -- (a node gives skill for sure up to 25 over what it needs, sometimes up to 100 over)
    local to, fit = math.min(300, (math.floor(s / 50) + 1) * 50), {}
    for _, e in pairs(nodes) do if e.sk <= s and s < e.sk + 75 then fit[#fit + 1] = e end end
    if #fit == 0 then for _, e in pairs(nodes) do if e.sk <= s and s < e.sk + 100 then fit[#fit + 1] = e end end end
    if #fit == 0 then break end
    table.sort(fit, function(a, b) if a.sk ~= b.sk then return a.sk > b.sk end return a.n > b.n end)
    local zs, st = {}, { from = s, to = to, nodes = {}, zones = {} }
    -- (zones: where the two best of them grow, not the other side's home lands)
    for i = 1, math.min(4, #fit) do
      st.nodes[i] = fit[i]
      if i <= 2 then for z, n in pairs(fit[i].z) do if HOME[z] == nil or HOME[z] == side() then zs[z] = (zs[z] or 0) + n end end end
    end
    for z, n in pairs(zs) do st.zones[#st.zones + 1] = { z, n } end
    table.sort(st.zones, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    out[#out + 1] = st
    s = to
  end
  return out
end

-- ------------------------------------------------------------------ buying and farming a material
-- key: what it's for (a step, the whole list): asked twice for the same thing nothing is added again, for another step the
-- numbers add up
local bought = {}
-- (from a vendor: on the buying trip, BuyTrip.lua; only = instead of what is on it. 2nd: him, 3rd: the arrow goes)
function PG.Buy(item, n, key, only)
  local BT = Q.BuyTrip
  if n > 0 and BT.Can(item, n, key) then
    local npc, led = BT.Add(item, n, key, only)
    return "vendor", npc, led
  end
  local E = _G.EyeKneed
  if E and E.Shop and E.Shop.Add and n > 0 then
    local whole = key == nil or key == "all"
    local old = E.Shop.Find and E.Shop.Find(item)
    -- (bought and ticked off, and you need more: a new entry)
    if old and (tonumber(old.got) or 0) >= (tonumber(old.want) or 1) and E.Shop.Remove then pcall(E.Shop.Remove, item); old = nil end
    -- (cleared or bought since: start afresh)
    if E.Shop.Find and not old then bought[item] = nil end
    local b = bought[item] or {}
    bought[item] = b
    local want = old and tonumber(old.want) or 0
    -- (the whole list holds what every step needs)
    if whole then
      if b.all and want >= n then return "had" end
      b.all = true
      if old and E.Shop.SetWant then pcall(E.Shop.SetWant, item, math.max(want, n)) else pcall(E.Shop.Add, item, n, true) end
    else
      -- (a tool's materials aren't in the whole list)
      local covered = b.all and not tostring(key):find("^tool")
      if b[key] or (covered and want >= n) then return "had" end
      b[key] = true
      if covered and old and E.Shop.SetWant then pcall(E.Shop.SetWant, item, n) else pcall(E.Shop.Add, item, n, true) end
    end
    return "shop"
  end
  return nil
end
-- so many more a click on "Auction list" would put on EyeKneed's list (as PG.Buy does it); 0: none
function PG.Adds(item, n, key)
  local S = _G.EyeKneed and _G.EyeKneed.Shop
  if not (S and S.Add) or n < 1 then return 0 end
  local old = S.Find and S.Find(item)
  if old and (tonumber(old.got) or 0) >= (tonumber(old.want) or 1) then old = nil end
  local b = (old or not S.Find) and bought[item] or {}
  local want = old and tonumber(old.want) or 0
  if key == nil or key == "all" then return old and S.SetWant and math.max(0, n - want) or b.all and want >= n and 0 or n end
  local covered = b.all and not tostring(key):find("^tool")
  if b[key] or covered and want >= n then return 0 end
  return covered and old and S.SetWant and n - want or n
end
function PG.Farm(item, n)
  local E = _G.EyeKneed
  if not (E and E.Farm and E.Farm.Add) then return nil end
  if E.Farm.CanFarm and not E.Farm.CanFarm(item) then return nil end
  pcall(E.Farm.Add, item, n)
  return "farm"
end
function PG.CanFarm(item)
  local E = _G.EyeKneed
  if E and E.Farm and E.Farm.CanFarm then local ok, v = pcall(E.Farm.CanFarm, item); return ok and v and true or false end
  return D.db.drop ~= nil and D.db.drop[item] ~= nil
end

-- ------------------------------------------------------------------ the window
local win
local W, H = 500, 580
local rows, nRow, y = {}, 0, 0
local open = {}                          -- steps unfolded by a click (the first one always is)
PG.line = nil                            -- the profession shown
function PG.Has(id) return NAME[id] ~= nil end
function PG.Method() return Q.prefs.profMethod == "cheap" and "cheap" or "fast" end
-- your professions first: { line, skill, max }
-- yours: { { profession, skill, cap }, ... }, { [profession] = skill }
function PG.Mine()
  local out, have = {}, {}
  if GetProfessions and GetProfessionInfo then
    local ok, a, b, c, d, e, f = pcall(GetProfessions)
    for _, i in pairs(ok and { a, b, c, d, e, f } or {}) do
      local ok2, _, _, rank, max, _, _, line = pcall(GetProfessionInfo, i)
      if ok2 and not Q.Secret(line) and line and NAME[line] and not have[line] and not Q.Secret(rank) and not Q.Secret(max) then
        have[line] = tonumber(rank) or 1
        out[#out + 1] = { line, tonumber(rank) or 1, tonumber(max) or 75 }
      end
    end
  end
  for line, rank in pairs(Q.Quests.Skills and Q.Quests.Skills() or {}) do
    if NAME[line] and not have[line] and not Q.Secret(rank) and type(rank) == "number" then
      have[line] = rank
      out[#out + 1] = { line, rank, math.min(300, math.max(75, math.ceil(rank / 75) * 75)) }
    end
  end
  table.sort(out, function(p, q) return L[NAME[p[1]]] < L[NAME[q[1]]] end)
  return out, have
end
local function coin(c)
  c = math.floor(c + 0.5)
  if c >= 10000 then return L("%dg %ds", math.floor(c / 10000), math.floor(c / 100) % 100) end
  if c >= 100 then return L("%ds", math.floor(c / 100)) end
  return L("%dc", c)
end
local isGather = PG.IsGather

local function newRow(i)
  local r = CreateFrame("Button", nil, win.body)
  r.hl = T.Glow(r, 0.06)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(r.icon)
  r.name = T.Text(r, 12, T.c.text)
  r.sub = T.Text(r, 10, T.c.dim)
  r.sub:SetWordWrap(false)
  r.val = T.Text(r, 11, T.c.gold)
  r.val:SetJustifyH("RIGHT")
  r.farm = T.Button(r, "Farm", 58, 18)
  r.farm:SetPoint("RIGHT", -6, 0)
  r.buy = T.Button(r, "Buy", 58, 18)
  r.buy:SetPoint("RIGHT", r.farm, "LEFT", -4, 0)
  r:SetScript("OnEnter", function(self)
    if not (self.item or self.tip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.item then GameTooltip:SetHyperlink("item:" .. self.item); GameTooltip:AddLine(" ") end
    for _, l in ipairs(self.tip or {}) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
  rows[i] = r
  return r
end
local function line(kind, name, sub, val, icon, indent)
  nRow = nRow + 1
  local r = rows[nRow] or newRow(nRow)
  r.item, r.tip, r.fn = nil, nil, nil
  indent = indent or 0
  r:ClearAllPoints(); r:SetPoint("TOPLEFT", indent, -y); r:SetPoint("TOPRIGHT", 0, -y)
  r.buy:Hide(); r.farm:Hide()
  r.buy.label:SetText(L["Buy"]); r.buy:SetWidth(58)
  r.farm.label:SetText(L["Farm"]); r.farm:SetWidth(58)
  r.buy:ClearAllPoints(); r.buy:SetPoint("RIGHT", r.farm, "LEFT", -4, 0)
  r.name:ClearAllPoints(); r.sub:ClearAllPoints(); r.val:ClearAllPoints(); r.icon:ClearAllPoints()
  r.icon:SetShown(icon ~= nil)
  local left = 8
  local h
  if icon then
    local sz = kind == "mat" and 18 or 26
    r.icon:SetTexture(icon); r.icon:SetSize(sz, sz); r.icon:SetPoint("LEFT", 6, 0)
    left = sz + 12
  end
  r.name:SetText(name); r.sub:SetText(sub or ""); r.val:SetText(val or "")
  r.name:SetWordWrap(kind == "text")
  if kind == "step" then
    h = 36
    r.val:SetPoint("RIGHT", -8, 0)
    r.name:SetPoint("TOPLEFT", left, -4); r.name:SetPoint("TOPRIGHT", r, "TOPRIGHT", -84, -4)
    r.sub:SetPoint("BOTTOMLEFT", left, 5); r.sub:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -84, 5)
    r.name:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
  elseif kind == "mat" then
    h = 22
    r.val:SetPoint("RIGHT", -132, 0)
    r.name:SetPoint("LEFT", left, 0); r.name:SetPoint("RIGHT", r, "RIGHT", -200, 0)
    r.name:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
  elseif kind == "head" then
    h = 24
    r.name:SetPoint("BOTTOMLEFT", 6, 4); r.name:SetPoint("BOTTOMRIGHT", -6, 4)
    r.name:SetTextColor(T.c.gold[1], T.c.gold[2], T.c.gold[3])
  else
    r.name:SetPoint("TOPLEFT", left, -3)
    r.name:SetWidth(W - 40 - indent)
    r.name:SetTextColor(T.c.dim[1], T.c.dim[2], T.c.dim[3])
    h = math.max(16, (r.name:GetStringHeight() or 12) + 6)
  end
  r:EnableMouse(kind == "step" or kind == "mat")
  r:SetHeight(h)
  r:Show()
  y = y + h
  return r
end
local function iconOf(item)
  return item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(item) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- what to farm for a material: the thing itself, or what a smelter makes it of (ore for bars)
function PG.FarmFor(item, n, line0, depth)
  -- (made with this profession or smelted: what goes into it)
  local mk = (line0 and maker(line0, item)) or maker(186, item)
  local r = mk and D.db.recipe[mk]
  if r and (depth or 0) <= 3 then
    local out = {}
    local crafts = math.ceil(n / (PG.Yield and PG.Yield(mk) or 1))         -- (two bars from one smelting)
    for it, c in pairs(r.re) do
      for _, e in ipairs(PG.FarmFor(it, c * crafts, line0, (depth or 0) + 1) or {}) do out[#out + 1] = e end
    end
    -- (two parts of the same ore are one line)
    local sum, one = {}, {}
    for _, e in ipairs(out) do
      if not sum[e[1]] then sum[e[1]] = { e[1], 0 }; one[#one + 1] = sum[e[1]] end
      sum[e[1]][2] = sum[e[1]][2] + e[2]
    end
    if #one > 0 then return one end
  end
  return PG.CanFarm(item) and { { item, n } } or nil
end
local function say(what, item, n)
  local name = D:Name("i" .. item)
  if what == "had" then Q:Print(L("%s is on EyeKneed's shopping list already.", name))
  elseif what == "shop" then Q:Print(L("%s x%d is on EyeKneed's shopping list.", name, n))
  elseif what == nil then Q:Print(L("%s: EyeKneed isn't loaded - it keeps the shopping list and the farm routes.", name)) end
end
-- the buttons of something to buy: from a vendor as the buying trip has it (the second one stands where "Farm" would), else the auction house list
local function trade(r, item, n, key, first)
  local bs = Q.BuyTrip.Buttons(item, n, key, first)
  if not bs then
    r.buy:Show()
    r.buy.label:SetText(L["Auction list"])
    r.buy.tip = "Puts what you still need on EyeKneed's shopping list for the auction house"
    r.buy:SetScript("OnClick", function() PG.BuyMat(item, n, key) end)
    bs = {}
  end
  local spare = not r.farm:IsShown()
  -- (no room for both: on the trip it's "Remove" that counts)
  if not spare and bs[1] and bs[1].kind == "on" then bs = { bs[2] } end
  for i, b in ipairs({ r.buy, spare and r.farm or nil }) do
    local e = bs[i]
    if e then
      b:Show(); b.label:SetText(e[1]); b.tip = e[3]
      b:SetScript("OnClick", e[2])
    end
  end
  local w = 6
  for _, b in ipairs({ r.farm, r.buy }) do
    if b:IsShown() then
      local tw = b.label:GetStringWidth()
      b:SetWidth(math.max(58, (not Q.Secret(tw) and tw or 50) + 14))
      w = w + b:GetWidth() + 4
    end
  end
  -- (one button alone: at the edge)
  r.buy:ClearAllPoints()
  if r.farm:IsShown() then r.buy:SetPoint("RIGHT", r.farm, "LEFT", -4, 0) else r.buy:SetPoint("RIGHT", -6, 0) end
  w = math.max(128, w)
  r.val:ClearAllPoints(); r.val:SetPoint("RIGHT", -w - 4, 0)
  r.name:SetPoint("RIGHT", r, "RIGHT", -w - 72, 0)
end
local function matRow(m, indent, line0, key)
  local item, need = m[1], m[2]
  local have = PG.Have(item)
  local missing = math.max(0, need - have)
  local price, how = PG.Price(item)
  local toLearn = m.made and PG.Learn(m.made, D.db.recipe[m.made]) == "trainer"
  local r = line("mat", (missing == 0 and "|cff7fdc5a" or "|cffffffff") .. need .. "x " .. D:Name("i" .. item) .. "|r"
    .. (have > 0 and Q.Color(T.HEX.dim, "  " .. L("(%d there)", have)) or "") .. (toLearn and Q.Color(T.HEX.accent, "  " .. L["learn it from a trainer"]) or ""), nil, missing > 0 and coin(price * missing) .. (how == "guess" and "?" or "") or Q.Color(T.HEX.good, L["done"]),
    iconOf(item), indent)
  r.item = item
  r.tip = { how == "vendor" and L("Sold by %s", D:Name("c" .. (PG.Seller(item) or 0))) or how == "auction" and L["Price: the auction house, as last seen"]
    or L["Price: a guess - no auction price seen yet"], m.made and L["You make these yourself with the same profession."] or nil }
  local farm = missing > 0 and PG.FarmFor(item, missing, line0)
  r.farm:SetShown(farm ~= nil and farm ~= false)
  r.farm.tip = "Puts what you still need on EyeKneed's farm list, with a route"
  r.farm:SetScript("OnClick", function()
    local ok
    for _, e in ipairs(farm or {}) do ok = PG.Farm(e[1], e[2]) or ok end
    if ok then if _G.EyeKneed.Farm.Open then pcall(_G.EyeKneed.Farm.Open) end else say(nil, item, missing) end
  end)
  if missing > 0 then trade(r, item, missing, key) end
  return missing
end
-- (the big window's page: the same buttons)
PG.Coin, PG.IconOf = coin, iconOf
function PG.BuyTip(item, ah)
  local _, how = PG.Price(item)
  return not ah and how == "vendor" and L["The arrow leads you to the nearest vendor who has it"] or L["Puts what you still need on EyeKneed's shopping list for the auction house"]
end
function PG.BuyMat(item, n, key, only, sure)
  local HB = Q.Hub
  -- (from a vendor: first the question, with how many and what it costs)
  if not sure and n > 0 and Q.BuyTrip.Can(item, n, key) then
    Q.BuyTrip.Ask(item, n, key, only, function(k) PG.BuyMat(item, k, key, only, true); if HB and HB.Soon then HB.Soon() end end)
    return
  end
  -- (from the auction house the same: how many, what they cost, what is on the list already. What it holds already is only shown)
  local on = HB and HB.OnList and HB.OnList(item) or 0
  if Q.MyCraft then Q.MyCraft.Seen() end
  local more = sure and 0 or PG.Adds(item, n, key)
  if more > 0 then
    local p, t = PG.OnSale(item)
    local v, how = p, "auction"
    if not v then v, how = PG.Price(item) end
    local note = {}
    if on > 0 then note[1] = L("On top of the %d on the shopping list.", on) end
    if PG.Have(item) > 0 then note[#note + 1] = L("You have %d in your bags and bank.", PG.Have(item)) end
    if PG.InMail(item) then note[#note + 1] = L("Bought already, look in your mailbox first: %s.", PG.InMail(item) .. " x " .. D:Name("i" .. item)) end
    note[#note + 1] = how ~= "auction" and L["Price: a guess - no auction price seen yet"] or t and L("Last seen there: %s", PG.When(t)) or nil
    Q.BuyTrip.Sure({ item = item, n = more, cost = v * more, guess = how ~= "auction" or nil, note = #note > 0 and table.concat(note, " ") or nil,
      where = L["Nothing is paid yet: it goes on EyeKneed's shopping list for the auction house."],
      yes = function() PG.BuyMat(item, n, key, only, true); if HB and HB.Soon then HB.Soon() end end })
    return
  end
  local before = HB and HB.ListNow and HB.ListNow()
  local what, _, led = PG.Buy(item, n, key, only)
  say(what, item, n)
  if not (HB and HB.ShowList) then return end
  -- (seen, not only said in the chat: the list opens beside the window with what's new on top)
  if what == "vendor" then local t = led and Q.BuyTrip.Where(); if t then HB.Say(t) end
  elseif what == "shop" or what == "had" then HB.ShowList(before, item) end
end
-- a recipe from the auction house: the question first, then it's on EyeKneed's list - or there it is already
-- is it on that list - or bought and ticked off there, and still in the mail?
function PG.Listed(item)
  if Q.Hub and Q.Hub.OnList and (Q.Hub.OnList(item) or 0) >= 1 then return true end
  local E = _G.EyeKneed
  local ok, e = pcall(E and E.Shop and E.Shop.Find or function() end, item)
  return ok and type(e) == "table" and (tonumber(e.got) or 0) >= (tonumber(e.want) or 1)
end
-- bought in the auction house and not taken out of your mailbox yet, as far as is known: how many; nil: none. Here as EyeKneed's list counts it
-- Q.char.ahMail = { got = { [item] = bought, as last seen on the list }, wait = { [item] = how many the mailbox holds } }
local function mailBook()
  local m = Q.char.ahMail
  if type(m) ~= "table" or type(m.got) ~= "table" or type(m.wait) ~= "table" then m = { got = {}, wait = {}, new = true }; Q.char.ahMail = m end
  return m
end
-- (the list changed: what was bought just now. Returns what was taken back: { [item] = n }, or nil; and what was
-- bought or ticked off: { [item] = true })
local entryN = {}                      -- { [item] = so many entries of it at the last look }
function PG.WatchBought()
  local E = _G.EyeKneed
  if not Q.char or not (type(E) == "table" and type(E.Shop) == "table" and E.Shop.List) then return end
  local ok, l = pcall(E.Shop.List)
  if not ok or type(l) ~= "table" then return end
  local m, now, there = mailBook(), {}, {}
  if type(m.last) ~= "table" then m.last = {} end
  for _, e in ipairs(l) do
    local it, got = type(e) == "table" and e.item, type(e) == "table" and tonumber(e.got) or 0
    if type(it) == "number" then
      there[it] = (there[it] or 0) + 1
      if got > 0 then now[it] = (now[it] or 0) + got end
    end
  end
  local back, up = nil, {}
  for it, k in pairs(there) do
    local d = (now[it] or 0) - (tonumber(m.got[it]) or 0)
    if d > 0 then up[it] = true end
    if d > 0 and not m.new then
      m.wait[it], m.last[it] = (tonumber(m.wait[it]) or 0) + d, d
    elseif d < 0 and (entryN[it] or k) <= k then
      -- (ticked off by hand and taken back - the entry is still there: that tick was no purchase. What was bought before it stays in the mail)
      m.wait[it] = math.max(0, (tonumber(m.wait[it]) or 0) - math.min(-d, tonumber(m.last[it]) or -d))
      if m.wait[it] == 0 then m.wait[it] = nil end
      m.last[it] = nil
      back = back or {}
      back[it] = -d
    end
  end
  m.got, m.new, entryN = now, nil, there
  return back, up
end
function PG.InMail(item)
  if not Q.char then return nil end
  PG.WatchBought()
  -- (MailWatch.lua: also what you bought in the auction house's own window)
  local n = math.max(tonumber(mailBook().wait[item]) or 0, Q.MailWatch and Q.MailWatch.Bought(item) or 0)
  return n > 0 and n or nil
end
Q:On("MAIL_CLOSED", function() if Q.char then PG.WatchBought(); mailBook().wait = {} end end)
function PG.BuyRecipe(item, spell)
  local HB = Q.Hub
  if PG.Listed(item) then if HB and HB.ShowList then HB.ShowList({ [item] = true }) end return end
  local E = _G.EyeKneed
  local function go()
    -- (it came, or you learned it, while the question stood there)
    if known(spell) or PG.InBags(item) > 0 or PG.Listed(item) then if HB and HB.Soon then HB.Soon() end return end
    PG.BuyMat(item, 1, "auction", nil, true)
    if HB and HB.Soon then HB.Soon() end
  end
  if not (E and E.Shop and E.Shop.Add) then go() return end
  local p, t = PG.OnSale(item)
  -- (nobody sells it any more: the way is worked out anew)
  if not p then PG.Forget(); if HB and HB.Soon then HB.Soon() end return end
  Q.BuyTrip.Sure({ item = item, n = 1, cost = p, why = L("For %s", PG.RecipeName(spell, D.db.recipe[spell])), note = t and L("Last seen there: %s", PG.When(t)) or nil,
    where = L["Nothing is paid yet: it goes on EyeKneed's shopping list for the auction house."], yes = go })
end
function PG.RecipeTip(item)
  local p, t = PG.OnSale(item)
  return (p and L("In the auction house for about %s, last seen %s.", PG.Coin(p), PG.When(t)) .. " " or "") .. PG.BuyTip(item, true)
end
function PG.FarmMat(item, n, line0)
  local ok
  for _, e in ipairs(n > 0 and PG.FarmFor(item, n, line0) or { { item, n } }) do ok = PG.Farm(e[1], e[2]) or ok end
  if ok then if _G.EyeKneed.Farm.Open then pcall(_G.EyeKneed.Farm.Open) end else say(nil, item, n) end
end
function PG.MatTip(m)
  local _, how = PG.Price(m[1])
  return { how == "vendor" and L("Sold by %s", D:Name("c" .. (PG.Seller(m[1], m[2]) or 0))) or how == "auction" and L["Price: the auction house, as last seen"]
    or L["Price: a guess - no auction price seen yet"], m.made and L["You make these yourself with the same profession."] or nil }
end
-- to the next rank: its quest, or its trainer / the vendor of its book
function PG.GoRank(npc, quest, ready)
  if quest then if ready and Q.GearGuide then Q.GearGuide.Focus(quest) end return end
  local bp = Q.Planner.NearestPoint(npc and D:Points("c" .. npc))
  if bp and Q.GearGuide then Q.GearGuide.WayTo(bp, D:Name("c" .. npc)) end
end
-- the profession's recipes you carry, unread (one you got or used up makes another way)
local carry = {}
local function carried(line0)
  local now = GetTime and GetTime() or 0
  if carry.line == line0 and now - carry.t < 1 then return carry.s end
  local s = {}
  for _, spell in ipairs(recipes(line0)) do
    local r = D.db.recipe[spell]
    for _, it in ipairs(not r.t and r.i or {}) do if PG.InBags(it) > 0 then s[#s + 1] = it end end
  end
  carry.line, carry.t, carry.s = line0, now, table.concat(s, ",")
  return carry.s
end
-- the way to 300 from this skill, worked out once for a skill and a method
function PG.RouteNow(line0, skill)
  local key = line0 .. ":" .. skill .. ":" .. PG.Method() .. ":" .. carried(line0) .. (PG.Scanned() and ":s" or "")
  if not (PG.route and PG.route.key == key) then
    local steps, money, to, all, guess = PG.Route(line0, skill, 300, PG.Method())
    PG.route = { key = key, steps = steps, money = money, to = to, all = all, guess = guess }
  end
  return PG.route
end
local function stepRow(line0, i, st)
  local r = st.r
  local learn = PG.LearnText(st)
  local unfolded = i == 1 or open[st.spell .. ":" .. st.to]
  local row = line("step", Q.Color(T.HEX.gold, st.from .. " - " .. st.to) .. "  " .. PG.RecipeName(st.spell, r),
    (learn and Q.Color(T.HEX.accent, learn)) or L["you know it"], L("about %d", st.crafts), iconOf(r.m))
  row.item = r.m
  row.tip = { L("Turns yellow at %d, green at %d, grey at %d.", r.y, r.g, r.r), L["Click: show or hide the materials"] }
  if st.how == "vendor" and learn then row.tip[#row.tip + 1] = L("The recipe costs %s%s.", coin(st.cost or 0), select(5, PG.Learn(st.spell, r)) and " " .. L["(limited stock - it can be sold out for a while)"] or "") end
  if learn and HIDDEN[st.npc] then row.tip[#row.tip + 1] = L[HIDDEN[st.npc]] end
  row.fn = function() local k = st.spell .. ":" .. st.to; open[k] = not open[k] or nil; PG.Refresh() end
  if unfolded then
    local s = st.how == "trainer" and learn and PG.LearnState(st.spell, line0)
    if s then
      local b = line("mat", PG.TrainerText(st.spell) or L["a trainer"], nil, nil, "Interface\\Icons\\INV_Misc_Book_09", 24)
      b.buy:Show(); b.buy.label:SetText(PG.CraftText(s)); b.buy:SetWidth(120)
      b.buy.tip = PG.CraftTip(s, line0)
      b.buy:SetScript("OnClick", function() PG.Craft(s) end)
    end
    if st.how == "vendor" and learn and PG.InBags(st.item) < 1 then
      local b = line("mat", D:Name("i" .. st.item), nil, coin(st.cost or 0), iconOf(st.item), 24)
      b.item = st.item
      if HIDDEN[st.npc] then line("text", Q.Color(T.HEX.accent, L[HIDDEN[st.npc]]), nil, nil, nil, 24) end
      trade(b, st.item, 1, "recipe")
    end
    if st.how == "auction" and learn and PG.InBags(st.item) < 1 then
      local b = line("mat", D:Name("i" .. st.item), nil, coin(PG.OnSale(st.item) or st.cost or 0), iconOf(st.item), 24)
      b.item = st.item
      b.buy:Show(); b.buy.label:SetText(L["Buy the recipe"]); b.buy:SetWidth(120)
      b.buy.tip = PG.RecipeTip(st.item)
      b.buy:SetScript("OnClick", function() PG.BuyRecipe(st.item, st.spell) end)
    end
    for _, m in ipairs(PG.Mats(line0, st)) do matRow(m, 24, line0, st.spell .. ":" .. st.to) end
  end
end
-- the tools a profession can't do without: { item, from skill }
local TOOLS = { [164] = { { 5956, 1 } }, [202] = { { 5956, 1 }, { 6219, 50 } }, [186] = { { 2901, 1 } }, [393] = { { 7005, 1 } },
  [333] = { { 6218, 1 }, { 6339, 100 }, { 11130, 150 }, { 11145, 200 }, { 16207, 290 } } }
function PG.Tools(line0, skill)
  local head, ahead
  for _, t in ipairs(TOOLS[line0] or {}) do
    if PG.Have(t[1]) == 0 and D:Item(t[1]) then
      -- (a better rod does what the ones before it do: only the ones still ahead)
      local later = false
      if line0 == 333 then for _, u in ipairs(TOOLS[333]) do if u[2] > t[2] and (PG.Have(u[1]) > 0 or u[2] <= skill) then later = true end end end
      -- (and of those ahead, the next one)
      if t[2] > skill then later = later or ahead; ahead = true end
      if not later then
        if not head then head = true; line("head", L["Tools you need"]) end
        local c, npc = PG.Vendor(t[1])
        local r = line("mat", D:Name("i" .. t[1]) .. (t[2] > skill and Q.Color(T.HEX.dim, "  " .. L("from skill %d", t[2])) or ""), nil, c and coin(c) or "", iconOf(t[1]))
        r.item = t[1]
        if c and npc then
          trade(r, t[1], 1, "recipe")
        else
          r.tip = { L["Made by a crafter - ask one, or make it yourself."] }
          for _, spell in ipairs(recipes(line0)) do
            local q = D.db.recipe[spell]
            if q.m == t[1] and type(q.re) == "table" then
              for _, m in ipairs(PG.Mats(line0, { r = q, crafts = 1, from = skill })) do matRow(m, 24, line0, "tool" .. t[1]) end
              break
            end
          end
        end
      end
    end
  end
end
-- what this one asks for it, as far as somebody saw it; else the usual price
function PG.PriceAt(item, npc)
  local p = D.db.vp and D.db.vp[npc] and D.db.vp[npc][item]
  return p and p[1] and p[1] > 0 and p[1] / math.max(1, p[2] or 1) or (PG.Vendor(item))
end
function PG.VendorText(st)
  -- (the one "Buy" leads to)
  local npc, p = nil, nil
  if st.item then npc, p = PG.Seller(st.item, 1) end
  npc = npc or st.npc
  p = p or npc and D:Points("c" .. npc)[1]
  local m = p and D:MapPos(p)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return D:Name("c" .. (npc or 0)) .. (info and info.name and (", " .. info.name) or "")
end

function PG.Build()
  nRow, y = 0, 0
  local list, have = PG.Mine()
  local cur
  for _, p in ipairs(list) do if p[1] == PG.line then cur = p end end
  if not PG.line then cur = list[1]; PG.line = cur and cur[1] or 197 end
  local line0 = PG.line
  local skill, max = cur and cur[2] or 1, cur and cur[3] or 75
  if not cur then line("text", L("You don't have %s yet - this is the way from 1.", L[NAME[line0]])) end
  -- the next rank, once your skill nears its cap
  if cur and max < 300 then
    local rank, need, npc, word, book, quest = PG.Rank(line0, skill, max)
    if rank and need then
      local ready = skill >= need[2] and (Q.player.level or 1) >= (need[3] or 0)
      local r = line("step", L("Train %s", L[word]), ready and Q.Color(T.HEX.good, L("Now: %s", book and D:Name("i" .. book) .. (npc and " - " .. PG.NpcName(npc) or "") or quest and L("Quest: %s", PG.QuestName(quest))
        or npc and PG.NpcName(npc) or L["a trainer"]))
        or L("From skill %d and level %d - before your skill reaches %d", need[2], math.max(1, need[3] or 1), max), "", "Interface\\Icons\\INV_Misc_Book_09")
      r.tip = { L("Without it your skill stops at %d.", max), npc and L["Click: the arrow leads you there"] or quest and L["Click: the route goes there first"] or nil }
      r.fn = function() PG.GoRank(npc, quest, ready) end
    end
  end
  if skill >= 300 then
    line("text", L["300 - you're done with this one."])
  elseif isGather(line0) then
    PG.Tools(line0, skill)
    line("head", L["Step by step"])
    for _, s in ipairs(PG.GatherSteps(line0, skill)) do
      if s.fish then
        line("step", Q.Color(T.HEX.gold, s.from .. " - " .. s.to) .. "  " .. L["Fish wherever you like"], L["Every catch can give a point. A lure helps where fish get away."], "", "Interface\\Icons\\Trade_Fishing")
      elseif s.nodes then
        local names, zones = {}, {}
        for k, e in ipairs(s.nodes) do names[k] = D:Name("o" .. e.id) end
        for k = 1, math.min(4, #s.zones) do
          local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(s.zones[k][1])
          zones[#zones + 1] = info and info.name or nil
        end
        local r = line("step", Q.Color(T.HEX.gold, s.from .. " - " .. s.to) .. "  " .. table.concat(names, ", "), table.concat(zones, ", "), "", iconOf(s.nodes[1].item))
        r.tip = { table.concat(names, ", "), L("Most of them in: %s", table.concat(zones, ", ")) }
        r.farm:Show(); r.val:SetText("")
        r.farm.tip = "Puts these on EyeKneed's farm list, with a route"
        r.farm:SetScript("OnClick", function()
          local ok
          for _, e in ipairs(s.nodes) do ok = PG.Farm(e.item, 0) or ok end
          if ok then if _G.EyeKneed.Farm.Open then pcall(_G.EyeKneed.Farm.Open) end else say(nil, s.nodes[1].item, 1) end
        end)
      else
        local r = line("step", Q.Color(T.HEX.gold, s.from .. " - " .. s.to) .. "  " .. L("Beasts of level %d-%d", s.low, s.high), L["Skin what you kill - grind mode finds you a place"], "",
          "Interface\\Icons\\INV_Misc_Pelt_Wolf_01")
        r.tip = { L["Click: the grind window"] }
        r.fn = function() if Q.Grind then Q.Grind.Show() end end
      end
    end
  else
    local rt = PG.RouteNow(line0, skill)
    line("text", PG.Method() == "fast" and L["Fast: the fewest crafts to 300."] or L["Cheap: the least money for materials."])
    if #rt.steps > 0 then line("text", L("About %d crafts, parts included, and about %s if you bought every material and recipe. Skill-ups are luck: the numbers are averages.", rt.all, coin(rt.money))) end
    if rt.guess > 0.3 and #rt.steps > 0 then
      local r = line("text", L["Many of these prices are guesses (?). Scan the auction house with EyeKneed or Auctionator and the ways are worked out with real ones."])
      r.tip = { L["Click: lead me there"] }
      r.fn = function() Q.Places.Auction() end
    end
    PG.Tools(line0, skill)
    line("head", L["Step by step"])
    local cap = max
    for i, s in ipairs(rt.steps) do
      -- (a rank to train before this step gets past the cap; the next one stands at the top already)
      while s.to > cap and cap < 300 do
        if cap > max or not cur then
          local _, need, _, word, book, quest = PG.Rank(line0, cap, cap)
          -- (the quests ask for the full skill of the rank before: at the cap, not before it)
          if need and quest then line("text", Q.Color(T.HEX.accent, L("At %d: %s (from level %d)", cap, L("Quest: %s", PG.QuestName(quest)), math.max(1, need[3] or 1))))
          elseif need then line("text", Q.Color(T.HEX.accent, L("Before %d: %s (from skill %d, level %d)", cap, book and D:Name("i" .. book) or L("Train %s", L[word]), need[2], math.max(1, need[3] or 1)))) end
        end
        cap = cap + 75
      end
      stepRow(line0, i, s)
    end
    if not D.db.recipe then line("text", L["ForeverDB needs an update."])
    elseif rt.to < 300 then line("text", L("From %d on there's no recipe a trainer or vendor sells: look for recipes that drop or need a reputation.", rt.to)) end
    if #rt.steps > 0 then
      line("head", L["Everything you need"])
      local shop = PG.Shopping(line0, rt.steps)
      local need = {}
      for _, m in ipairs(shop) do if matRow(m, 0, line0, "all") > 0 then need[#need + 1] = m end end
      PG.need = need
    end
  end
  for i = nRow + 1, #rows do rows[i]:Hide() end
  win.body:SetHeight(math.max(1, y))
  return have
end
-- (the button's own hover colours the label again)
function PG.Colors()
  local m = PG.Method()
  win.fast.label:SetTextColor(unpack(m == "fast" and T.c.gold or T.c.dim))
  win.cheap.label:SetTextColor(unpack(m == "cheap" and T.c.gold or T.c.dim))
end
function PG.Refresh()
  if not (win and win:IsShown()) then return end
  local _, have = PG.Mine()
  PG.Build()
  local craft = not isGather(PG.line)
  win.prof:SetText(L[NAME[PG.line]])
  win.fast:SetShown(craft); win.cheap:SetShown(craft)
  PG.Colors()
end
-- the professions in the order the button goes round: yours first, then the others
function PG.Next()
  local list, have = PG.Mine()
  local all = {}
  for _, p in ipairs(list) do all[#all + 1] = p[1] end
  for _, t in ipairs({ PG.CRAFTS, PG.GATHER }) do for _, l in ipairs(t) do if not have[l] then all[#all + 1] = l end end end
  local at = 0
  for i, l in ipairs(all) do if l == PG.line then at = i end end
  PG.line = all[at % #all + 1]
  if win then win.scroll:SetVerticalScroll(0) end
  PG.Refresh()
end
-- (own: the window with everything in one list, also when the big window has the guides)
function PG.Show(which, own, guide)
  -- (guide: the way to 300 is what was asked for, not "Workbench")
  if guide and Q.char then Q.char.profMine = nil end
  if which then PG.line = which end
  if not own and Q.Hub and Q.Hub.Take("prof", which) then return end
  if not win then
    win = T.Window("QuesticusProfGuide", W, H, "Profession guide", nil)
    win.prof = T.Button(win, "", 150, 22)
    win.prof:SetPoint("TOPLEFT", 10, -32)
    win.prof.tip = "Click for the next profession - yours first."
    win.prof:SetScript("OnClick", function() PG.Next() end)
    win.cheap = T.Button(win, "Cheap", 80, 22)
    win.cheap:SetPoint("TOPRIGHT", -10, -32)
    win.cheap.tip = "The way that costs the least in materials."
    win.fast = T.Button(win, "Fast", 80, 22)
    win.fast:SetPoint("RIGHT", win.cheap, "LEFT", -6, 0)
    win.fast.tip = "The way with the fewest crafts."
    for key, b in pairs({ fast = win.fast, cheap = win.cheap }) do
      b:SetScript("OnClick", function() Q.prefs.profMethod = key; wipe(open); PG.Refresh() end)
      b:HookScript("OnLeave", PG.Colors)
    end
    win.scroll = CreateFrame("ScrollFrame", nil, win)
    win.scroll:SetPoint("TOPLEFT", 8, -60)
    win.scroll:SetPoint("BOTTOMRIGHT", -8, 10)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(W - 16, 1)
    win.scroll:SetScrollChild(win.body)
    T.Scrolls(win.scroll, win.body, 60)
  end
  -- (a profession you gave up: its recipes are gone with it)
  local _, have = PG.Mine()
  if next(have) and Q.char and type(Q.char.profKnown) == "table" then
    for spell in pairs(Q.char.profKnown) do
      local r = D.db.recipe and D.db.recipe[spell]
      if r and r.s and not have[r.s] then Q.char.profKnown[spell] = nil end
    end
  end
  PG.Forget()                              -- (prices and what you know can have changed since)
  wipe(makes)
  if Q.Bosses and Q.Bosses.Front then Q.Bosses.Front(win) else win:Show() end
  PG.Refresh()
end
function PG.Toggle() if Q.Hub and Q.Hub.Flip("prof") then return end if win and win:IsShown() then win:Hide() else PG.Show() end end
-- a button on the game's profession window: this guide, for the profession that's open
local tab
-- is it there to see (a skin or a setting can leave it shown at alpha 0)?
local function seen(r)
  if not (r and r.GetAlpha and r.IsShown) then return false end
  local a = r:GetAlpha()
  return r:IsShown() and not (type(a) == "number" and not Q.Secret(a) and a < 0.05) and true or false
end
-- in its title bar (20 high), left, beside the round icon; at the edge where a skin hid that. (The game's round "i" stands there on
-- other clients, its ring ends at 94; Forever hides it, sometimes only once it could be seen: asked with IsVisible)
local function placeTab(f)
  local bar = f.TitleContainer
  local pic = f.PortraitContainer and (f.PortraitContainer.portrait or f.PortraitContainer) or f.portrait
  local help = f.CraftingPage and f.CraftingPage.TutorialButton
  local x = seen(help) and help.IsVisible and help:IsVisible() and 96 or seen(pic) and 62 or 8
  tab:ClearAllPoints()
  tab:SetPoint("TOPLEFT", f, "TOPLEFT", x, -2)
  -- (the bar and its border are drawn far above the window's own things)
  tab:SetFrameLevel(((bar and bar.GetFrameLevel and bar:GetFrameLevel()) or f:GetFrameLevel()) + 5)
  local w = tab.label:GetStringWidth()
  w = type(w) == "number" and not Q.Secret(w) and w > 0 and math.ceil(w) + 16 or 130
  tab:SetWidth(w)
  -- (EllesmereUI's own tabs in the title bar: laid out again when it takes other room than before)
  if tab.x ~= x or tab.w ~= w then
    tab.x, tab.w = x, w
    local PT = type(_G.EllesmereUI) == "table" and _G.EllesmereUI.ProfessionTabs
    if type(PT) == "table" and PT.Refresh then pcall(PT.Refresh) end
  end
end
Q:On("TRADE_SKILL_SHOW", function()
  Q.After(0.1, function()
    local f = _G.ProfessionsFrame or _G.TradeSkillFrame
    if not f or (InCombatLockdown and InCombatLockdown()) then return end
    if f.IsForbidden and f:IsForbidden() then return end
    if tab then return placeTab(f) end
    -- (a child of the window itself: EllesmereUI's own tabs in the title bar make room for those)
    tab = T.Button(f, "Profession guide", 130, 18)
    placeTab(f)
    tab.tip = "Questicus: from your skill to 300 step by step, fast or cheap."
    tab:SetScript("OnClick", function()
      local C, id = C_TradeSkillUI, nil
      if C and C.GetBaseProfessionInfo then
        local ok, info = pcall(C.GetBaseProfessionInfo)
        id = ok and type(info) == "table" and info.professionID or nil
      end
      PG.Show(NAME[id] and id or nil)
    end)
  end)
end)
local function again() if win and win:IsShown() then Q.Throttle("profguide", 0.5, PG.Refresh) end end
Q:On("SKILL_LINES_CHANGED", again)
Q:On("BAG_UPDATE_DELAYED", again)
local function learned()
  PG.knownAt = (PG.knownAt or 0) + 1
  wipe(makes); PG.route = nil; again()
  if Q.Hub and Q.Hub.Shown("prof") then Q.Hub.Soon(0.1) end
end
-- which professions' own windows this character has had read: { [profession] = true } (from before this was kept: those with a recipe noted)
local function readOnes()
  local c = Q.char
  if type(c.profRead) ~= "table" then
    c.profRead = {}
    for spell in pairs(type(c.profKnown) == "table" and c.profKnown or {}) do
      local r = D.db.recipe and D.db.recipe[spell]
      if r and r.s then c.profRead[r.s] = true end
    end
  end
  return c.profRead
end
-- (a recipe a trainer or an item just taught you: known at once, not only when the window is opened next)
local function taught(spell)
  if type(spell) == "number" and not Q.Secret(spell) and Q.char and D.db and D.db.recipe and D.db.recipe[spell] then
    readOnes()
    if type(Q.char.profKnown) ~= "table" then Q.char.profKnown = {} end
    Q.char.profKnown[spell] = true
  end
  learned()
end
Q:On("LEARNED_SPELL_IN_TAB", taught)
Q:On("LEARNED_SPELL_IN_SKILL_LINE", taught)       -- (its newer name)
Q:On("NEW_RECIPE_LEARNED", taught)
-- has this character's own window of a profession been read yet? (before that Questicus can't tell a recipe you lack from one it hasn't seen)
function PG.HasRead(line0) return Q.char ~= nil and D.db ~= nil and readOnes()[line0] == true end
-- the profession window knows best which recipes you have
Q:On("TRADE_SKILL_LIST_UPDATE", function()
  local C = C_TradeSkillUI
  if not (C and C.GetAllRecipeIDs and C.GetRecipeInfo and Q.char) then return end
  Q.Throttle("profknown", 1, function()
    -- (someone else's, the guild's or an NPC's window: asked now, not when the event came)
    for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
      if C[f] then
        local ok, v = pcall(C[f])
        if not ok or Q.Secret(v) or v then return end
      end
    end
    local ok, ids = pcall(C.GetAllRecipeIDs)
    local k, new = type(Q.char.profKnown) == "table" and Q.char.profKnown or {}, false
    local read = readOnes()
    for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
      local ok2, info = pcall(C.GetRecipeInfo, id)
      if ok2 and type(info) == "table" and not Q.Secret(info.learned) then
        local v = info.learned and true or nil
        if k[id] ~= v then k[id] = v; new = true end
        local r = D.db.recipe and D.db.recipe[id]
        if r and r.s and not read[r.s] then read[r.s] = true; new = true end
      end
    end
    if new then Q.char.profKnown = k; learned() end
  end)
end)
Q:Command("prof", "the profession guide: from your skill to 300 step by step, fast or cheap, every material to buy or farm", function() PG.Toggle() end)
