-- The guide wheel of the Professions page (user 2026-12-24: "display crafting milestone along the wheel, like for example high value
-- items ... and other like transmutes or really really good items. And also display how to get them when hovered over/clicked", "applying it
-- to all professions", and of the three drafts: "Page one"). Skill 1 to 300 goes round once, from the top; what you have is lit, your way
-- shows in two tones, a step at a time. On the rim stand the milestones, each with a mark on the ring at the skill it takes; in the middle the step
-- you're on, or the milestone under the mouse. WHICH things are milestones is picked by hand here; how to get one is always worked out from
-- ForeverDB. The middle is a board of its own: the mouse moving over the rim repaints only that.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local PG = Q.ProfGuide
local HB = Q.Hub
local GG = Q.GearGuide
local FM = Q.Farm
local K = T.Kit
local floor, max, min = math.floor, math.max, math.min
local sin, cos, rad, pi = math.sin, math.cos, math.rad, math.pi
local PW = {}
Q.ProfWheel = PW

-- crafts: the recipe's spell; herbs and veins: the object; leathers: the item
PW.MARKS = {
  [171] = { 6624, 11459, 11464, 17187, 17562, 17571, 17580, 17635, 17637 },
  [164] = { 3508, 15296, 1317964, 20872, 16729, 16741, 16994, 16991, 23653 },
  [165] = { 22711, 19067, 19084, 19085, 19097, 20853, 22727, 22927, 22926 },
  [197] = { 18405, 18560, 18445, 22902, 18456, 18457, 18458, 18455, 23666 },
  [202] = { 3936, 9273, 3969, 23077, 23078, 19814, 19830, 22795, 22704 },
  [333] = { 13890, 13898, 20051, 23800, 20034, 20025, 20032, 22749, 22750 },
  [185] = { 8238, 15906, 15933, 18240, 18243, 22761, 1225763, 25659 },
  [129] = { 3276, 7928, 7929, 10840, 10841, 18629, 18630, 23787 },
  [182] = { 2045, 657388, 2046, 180165, 142144, 176584, 176587, 176588, 176589 },
  [186] = { 1733, 1735, 1734, 2040, 2047, 165658, 324, 175404 },
  [393] = { 15419, 15412, 15408, 15423, 15417, 15415, 15416, 15414 },
}
-- (not made whenever you like: once in so many days; and the ones that are better known by the spell's name than by what comes out)
local DAYS = { [18560] = 4, [17187] = 2, [17562] = 1 }
-- recipes ForeverDB has no source for (from the Classic guides): what the text says
local BYHAND = { [22704] = "The schematic lies on the floor in Blackrock Depths, near Golem Lord Argelmach.",
  [25659] = "The recipe is the reward of the quest Dirge's Kickin' Chimaerok Chops in Tanaris." }
-- the quest that gives an item (looked through once): its number, one you can still do first
local gives
local function questOf(item)
  if not gives or gives.db ~= D.db then
    gives = { db = D.db }
    local function add(it, q) if type(it) == "number" and it > 100 then local l = gives[it]; if not l then l = {}; gives[it] = l end l[#l + 1] = q end end
    for q, v in pairs(D.db.rew or {}) do for _, l in pairs(type(v) == "table" and v or {}) do for _, it in ipairs(type(l) == "table" and l or { l }) do add(it, q) end end end
    for q, r in pairs(D.db.qrw or {}) do for k = 3, 4 do for _, it in ipairs(type(r[k]) == "table" and r[k] or {}) do add(it, q) end end end
    for it, l in pairs(gives) do if type(it) == "number" then table.sort(l) end end
  end
  local done
  for _, q in ipairs(gives[item] or {}) do
    if D:Quest(q) and Q.Quests:CanEverTake(q) then if Q.Quests.done[q] then done = done or q else return q, false end end
  end
  return done, done ~= nil
end
local BYSPELL = { [17187] = true, [17562] = true }
local TOP, SPAN = -82, 344                                -- (degrees: a small gap at the top between 300 and 1)
local function angle(v) return TOP + min(300, max(0, v)) / 300 * SPAN end

-- ------------------------------------------------------------------ what a milestone is and how to get it
-- (creatures ForeverDB has no spot for: the dungeon they're in)
local INSIDE = { c1853 = 2057, c10442 = 1583, c10447 = 1583 }
local function placeOf(key)
  local p = D:Points(key)[1] or INSIDE[key] and { dungeon = INSIDE[key] }
  if not p then return nil end
  if p.dungeon then local d = D:Dungeon(p.dungeon); return d and d[1] and L[d[1]] or nil, true end
  local m = D:MapPos(p)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  if info and info.name then return info.name, false end
  -- (inside a raid: no map of its own, but a name)
  local ok, z = pcall(GetRealZoneText or error, p.i)
  return ok and p.i ~= 0 and p.i ~= 1 and type(z) == "string" and z ~= "" and z or nil, p.i ~= 0 and p.i ~= 1
end
local function nearest(keys)
  -- (somebody in a dungeon: its entrance, when nobody stands outside)
  for _, inside in ipairs({ false, true }) do
    local bp, bk = Q.Planner.NearestOf(keys, function(p) return (p.dungeon ~= nil) == inside and D:MapPos(p) ~= nil end)
    if bp then return bp, bk end
  end
end
local function leadTo(keys, tip) return nearest(keys) and { L["Lead me there"], PW.Lead(keys), tip } or nil end
function PW.Lead(keys) return function() local p, k = nearest(keys); if p then GG.WayTo(p, D:Name(k)) end end end
local function pct(v) v = v * 100; return v >= 1 and ("%d%%"):format(floor(v + 0.5)) or L["under 1%"] end
-- the recipe of a craft: its words, its buttons { text, fn, tip }
local function recipeOf(spell, r)
  local how, item, cost = PG.Learn(spell, r)
  if how == "known" then return L["You know it."], {}, true end
  if how == "trainer" then
    return L["Learn it from a trainer."], { leadTo(PG.TrainerKeys(r)) }
  end
  if PG.InBags(item or 0) > 0 then return L["The recipe is in your bags: use it to learn it."], {} end
  -- (the recipe that is the easiest to come by: sold to everybody, sold to friends, dropped)
  local best
  for _, it in ipairs(r.i or {}) do
    local fac, stand = FM.RepOf(it)
    local src = D:ItemSources(it)
    local drops, sold = {}, {}
    for _, s in ipairs(src) do
      -- (one nobody has a name for yet is no help)
      local nameless = s.key:sub(1, 1) == "c" and not (D.db.npc[tonumber(s.key:sub(2))] or {})[1]
      if nameless then -- nothing
      elseif not s.vendor then drops[#drops + 1] = s elseif PG.Ours(tonumber(s.key:match("%d+")) or 0) then sold[#sold + 1] = s end
    end
    local e = { it = it, fac = #sold > 0 and fac or nil, stand = stand, drops = drops, sold = sold }
    e.quest, e.did = questOf(it)
    e.rank = (#sold > 0 and not fac) and 1 or e.quest and not e.did and 1.5 or #sold > 0 and 2 or #drops > 0 and 3 or e.quest and 3.5 or 4
    if not best or e.rank < best.rank then best = e end
  end
  if BYHAND[spell] and (not best or best.rank == 4) then return L[BYHAND[spell]], {} end
  if not best then return L["Questicus doesn't know yet how to learn it."], {} end
  local it = best.it
  local buy = { L["Buy the recipe"], function() PG.BuyMat(it, 1, "recipe"); HB.Soon() end, PG.BuyTip(it) }
  if best.rank == 1 then
    local names, keys = nil, {}
    for i, s in ipairs(best.sold) do keys[i] = s.key end
    local _, k = nearest(keys)
    k = k or keys[1]
    local where = placeOf(k)
    names = D:Name(k) .. (where and ", " .. where or "")
    -- (somebody you can't see without doing something first)
    local need = PG.HIDDEN[tonumber(k:match("%d+")) or 0]
    need = need and L[need]
    return L("The recipe is sold by %s.", names) .. (how == "vendor" and cost and cost > 0 and " " .. L("It costs %s.", PG.Coin(cost)) or "") .. (need and " " .. need or ""), { leadTo(keys, need) }
  elseif best.quest and (best.rank == 1.5 or best.rank == 3.5) then
    local q = best.quest
    local rec = D:Quest(q)
    local text = L("The recipe is a reward of the quest %s (level %d).", PG.QuestName(q), rec[2] or 1)
    if best.did then return text .. " " .. L["You've done that quest."], { buy } end
    local k = (D:Givers(q) or {})[1]
    local where = k and placeOf(k)
    if k then text = text .. " " .. L("It begins with %s.", D:Name(k) .. (where and ", " .. where or "")) end
    return text, { { L["Lead me there"], function() GG.Focus(q); HB.Soon() end, L["The route goes for this quest first."] } }
  elseif best.rank == 2 then
    local go = FM.ToGo(best.fac, best.stand)
    local keys = {}
    for i, s in ipairs(best.sold) do keys[i] = s.key end
    local who = select(2, nearest(keys)) or keys[1]
    local where = placeOf(who)
    local text = L("The recipe is sold by %s.", D:Name(who) .. (where and ", " .. where or "")) .. " " .. FM.RepText(it)
    if go > 0 then return text, { { L["Farm rep"], function() FM.Rep(best.fac, best.stand, it); HB.Soon() end } } end
    return text, { leadTo({ who }) }
  elseif best.rank == 3 then
    local s = best.drops[1]
    -- (from many: all in one place, or anywhere)
    if #best.drops >= 3 and best.drops[2].chance >= s.chance * 0.3 or #best.drops >= 12 then
      local n, known, top, topN = {}, 0, nil, 0
      for i = 1, min(60, #best.drops) do
        local z = placeOf(best.drops[i].key)
        if z then known = known + 1; n[z] = (n[z] or 0) + 1; if n[z] > topN then top, topN = z, n[z] end end
      end
      if topN >= 3 and topN >= known * 0.5 then return L("The recipe drops from several creatures in %s (%s at most).", top, pct(s.chance)), { buy } end
    end
    if #best.drops >= 12 then return L["The recipe drops all over the world, very rarely. The auction house is the best place to look."], { buy } end
    local where, inside = placeOf(s.key)
    local text = L("The recipe drops from %s (%s).", D:Name(s.key) .. (where and ", " .. where or ""), pct(s.chance))
    local b = {}
    if not inside and (s.key:sub(1, 1) ~= "c" or PG.Reachable(tonumber(s.key:match("%d+")) or 0)) then b[1] = leadTo({ s.key }) end
    -- (hardly ever seen: buying it first)
    table.insert(b, s.chance < 0.05 and 1 or #b + 1, buy)
    return text, b
  end
  return L["Questicus doesn't know yet where its recipe comes from."], {}
end
-- (for sale in the auction house, too: that is said as well, and "Buy the recipe" is the one from there)
local function getRecipe(spell, r)
  local how, item, cost = PG.Learn(spell, r)
  local text, list, known = recipeOf(spell, r)
  if how ~= "auction" or PG.InBags(item) > 0 then return text, list, known end
  local out, put = {}, { PG.Listed(item) and L["On the list"] or L["Buy the recipe"], function() PG.BuyRecipe(item, spell); HB.Soon() end, PG.RecipeTip(item) }
  for _, b in ipairs(list) do out[#out + 1] = b[1] == L["Buy the recipe"] and put or b; if out[#out] == put then put = nil end end
  if put then out[#out + 1] = put end
  return text .. " " .. L("In the auction house for about %s.", PG.Coin(cost)), out
end
-- for any recipe (MyCraft.lua): what to do for it, its buttons, do you know it
function PW.How(spell) local r = D.db.recipe and D.db.recipe[spell]; if r then return getRecipe(spell, r) end end
-- how it is come by, in a word: "given", "trainer", "vendor", "auction", "quest", "rep", "drop", "none"
function PW.Kind(spell, r)
  local how = PG.Learn(spell, r)
  if how == "known" then return "given" elseif how then return how end
  if r.t and #PG.TrainerKeys(r) > 0 then return "trainer" end
  local best = BYHAND[spell] and 3 or 9
  for _, it in ipairs(r.i or {}) do
    local q, did = questOf(it)
    if q and not did then best = min(best, 1) end
    for _, npc in ipairs(D:Sellers(it)) do if PG.Ours(npc) then best = min(best, FM.RepOf(it) and 2 or 0) end end
    local d, o = D.db.drop and D.db.drop[it], D.db.odrop and D.db.odrop[it]
    if d and d[1] or o and o[1] or D.db.idrop and D.db.idrop[it] or did then best = min(best, 3) end
  end
  return best == 0 and "vendor" or best == 1 and "quest" or best == 2 and "rep" or best == 3 and "drop" or "none"
end
local function craftMark(line, spell)
  local r = D.db.recipe and D.db.recipe[spell]
  if not r or r.s ~= line then return nil end
  local rec = r.m and D:Item(r.m)
  local icon = r.m and PG.IconOf(r.m)
  local name = BYSPELL[spell] and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)
  if type(name) ~= "string" or name == "" then name = PG.RecipeName(spell, r) end
  if not icon then icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell) end
  if not icon then local it = r.i and r.i[1]; icon = it and PG.IconOf(it) or "Interface\\Icons\\Trade_Engraving" end
  return { key = "s" .. spell, skill = max(1, PG.SkillAt(spell, r)), name = name, short = line == 333 and name:match("^Enchant (.+)$") or nil, item = r.m, icon = icon, q = line == 333 and 3 or rec and rec[2] or 1,
    known = PG.Known(spell), get = function()
      local text, buttons, known = getRecipe(spell, r)
      if DAYS[spell] then text = (DAYS[spell] == 1 and L["It can be made once a day."] or L("It can be made once every %d days.", DAYS[spell])) .. " " .. text end
      if type(r.re) == "table" and next(r.re) then
        buttons[#buttons + 1] = { L["Materials"], function()
          -- (first the question, with every one of them and what it costs)
          local rows, cost, guess = {}, 0, false
          for it, n in pairs(r.re) do
            local miss = n - PG.Have(it) - (HB.OnList(it) or 0)
            if miss > 0 then local p, how = PG.Price(it); rows[#rows + 1] = { item = it, n = miss, cost = p * miss, each = miss > 1 and p or nil, guess = how == "guess" }; cost, guess = cost + p * miss, guess or how == "guess" end
          end
          if not rows[1] then HB.Say(L["You have everything for one."]) return end
          table.sort(rows, function(a, b) if a.cost ~= b.cost then return a.cost > b.cost end return a.item < b.item end)
          Q.BuyTrip.Sure({ rows = rows, cost = cost, guess = guess, yesText = #rows == 1 and L["Yes, get it"] or L["Yes, get all of it"],
            where = L["Nothing is paid yet: it goes on EyeKneed's shopping list for the auction house."], yes = function()
              local before = HB.ListNow and HB.ListNow()
              local last
              for it, n in pairs(r.re) do local miss = n - PG.Have(it); if miss > 0 and GG.Shopping(it, miss) then last = it end end
              if last then HB.ShowList(before, last) end
            end })
        end, L["Puts what one takes on EyeKneed's shopping list"] }
      end
      return text, buttons, known
    end }
end
local function nodeMark(line, id)
  local g = D.db.gnode and D.db.gnode[id]
  if not (g and g.sk and g.i and g.i[1]) then return nil end
  local rec = D:Item(g.i[1])
  return { key = "o" .. id, skill = max(1, g.sk), name = D:Name("o" .. id), item = g.i[1], icon = PG.IconOf(g.i[1]), q = rec and rec[2] or 1, get = function()
    -- (every object of that name counts)
    local z, l, name = {}, {}, D:EName("o" .. id)
    for o, e in pairs(D.db.gnode) do if e.k == g.k and e.sk == g.sk and D:EName("o" .. o) == name then for m, n in pairs(e.z or {}) do z[m] = (z[m] or 0) + n end end end
    for m, n in pairs(z) do l[#l + 1] = { m, n } end
    table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local names = {}
    for i = 1, min(3, #l) do local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(l[i][1]); names[#names + 1] = info and info.name or nil end
    return #names > 0 and L("Most of them: %s.", table.concat(names, ", ")) or "", { { L["Farm route"], function() PG.FarmMat(g.i[1], 0, line) end, L["Puts these on EyeKneed's farm list, with a route"] } }
  end }
end
-- (skill a creature needs: 10 a level above 10 up to level 20, 5 a level after)
local function skinSkill(lv) return lv <= 20 and max(1, (lv - 10) * 10) or lv * 5 end
local function skinMark(line, item)
  local s = D.db.skin and D.db.skin[item]
  local rec = D:Item(item)
  if not (type(s) == "table" and rec) then return nil end
  local l = {}
  for i = 1, #s - 1, 2 do local n = D.db.npc[s[i]]; if n and n[1] and tonumber(n[3]) then l[#l + 1] = { s[i], tonumber(s[i + 1]) or 0, tonumber(n[3]), PG.Reachable(s[i]) and 1 or 2 } end end
  table.sort(l, function(a, b) if a[4] ~= b[4] then return a[4] < b[4] end if a[2] ~= b[2] then return a[2] > b[2] end if a[3] ~= b[3] then return a[3] < b[3] end return a[1] < b[1] end)
  if not l[1] then return nil end
  return { key = "i" .. item, skill = min(300, skinSkill(l[1][3])), name = D:Name("i" .. item), item = item, icon = PG.IconOf(item), q = rec[2], get = function()
    local where, inside = placeOf("c" .. l[1][1])
    local b = {}
    if not inside and l[1][4] == 1 then b[1] = leadTo({ "c" .. l[1][1] }) end
    return L("Skinned from %s.", D:Name("c" .. l[1][1]) .. (where and ", " .. where or "")), b
  end }
end
local kept, keptAt = {}, nil
-- the milestones of a profession, by skill
function PW.List(line)
  -- (names come in the game's language once it has loaded them: worked out again with every new look at your recipes)
  local at = tostring(PG.knownAt or 0) .. ":" .. tostring(Q.player.faction) .. ":" .. floor((GetTime and GetTime() or 0) / 5)
  if keptAt ~= at then kept, keptAt = {}, at end
  -- (fishing: the rank you have; nothing else tells that)
  local mySkill, cap = 0, 0
  if line == 356 then for _, p in ipairs((PG.Mine())) do if p[1] == 356 then mySkill, cap = p[2], p[3] end end end
  local id0 = line .. ":" .. mySkill .. ":" .. cap
  local l = kept[id0]
  if l then return l end
  l = {}
  local make = (line == 182 or line == 186) and nodeMark or line == 393 and skinMark or craftMark
  for _, id in ipairs(PW.MARKS[line] or {}) do l[#l + 1] = make(line, id) or nil end
  if line == 356 then
    -- (nothing to craft: its ranks are its milestones)
    for to = 75, 225, 75 do
      local _, need, npc, word, book, quest = PG.Rank(356, 1, to)
      if need then
        l[#l + 1] = { key = "r" .. to, known = cap > to, skill = max(need[2] or 1, 1), name = L("Train %s", L[word]), icon = book and PG.IconOf(book) or "Interface\\Icons\\Trade_Fishing", q = 2, item = book, get = function()
          local who = quest and L("Quest: %s", PG.QuestName(quest)) or npc and PG.NpcName(npc) or L["a trainer"]
          return who .. ". " .. L("From skill %d and level %d.", need[2], max(1, need[3] or 1)),
            -- (a quest: only once you can take it)
            cap <= to and (npc or quest and mySkill >= need[2] and (Q.player.level or 1) >= (need[3] or 0)) and { { L["Lead me there"], function() PG.GoRank(npc, quest, true) end } } or {}
        end }
      end
    end
  end
  table.sort(l, function(a, b) if a.skill ~= b.skill then return a.skill < b.skill end if a.q ~= b.q then return a.q < b.q end return a.key < b.key end)
  kept[id0] = l
  return l
end

-- ------------------------------------------------------------------ the drawing
-- where the round icons stand: each at its skill's angle, moved along as far as it takes to have `gap` degrees between two
function PW.Spread(list, gap)
  local a, n = {}, #list
  for i, m in ipairs(list) do a[i] = angle(m.skill) end
  gap = min(gap, SPAN / max(1, n))
  for _ = 1, 60 do
    local moved = false
    for i = 1, n - 1 do
      local miss = gap - (a[i + 1] - a[i])
      if miss > 0.01 then a[i], a[i + 1], moved = a[i] - miss / 2, a[i + 1] + miss / 2, true end
    end
    if n > 0 then
      if a[1] < TOP then a[1], moved = TOP, true end
      if a[n] > TOP + SPAN then a[n], moved = TOP + SPAN, true end
    end
    if not moved then break end
  end
  -- (still too close at an end: one after the other from there)
  for i = 2, n do a[i] = max(a[i], a[i - 1] + gap) end
  if n > 0 and a[n] > TOP + SPAN then a[n] = TOP + SPAN; for i = n - 1, 1, -1 do a[i] = min(a[i], a[i + 1] - gap) end end
  return a
end
-- a round picture with a ring round it (the milestones); o = { sel, fn, enter, leave, mark, dim }
function K:Node(x, y, s, icon, color, o)
  local f = self:Take("node", function(c)
    local z = CreateFrame("Button", nil, c.body)
    z.icon = z:CreateTexture(nil, "ARTWORK")
    z.icon:SetPoint("TOPLEFT", 2, -2); z.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    z.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if z.CreateMaskTexture then
      local ok, m = pcall(z.CreateMaskTexture, z)
      if ok and m and pcall(m.SetTexture, m, "Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") then
        m:SetAllPoints(z.icon); pcall(z.icon.AddMaskTexture, z.icon, m)
      end
    end
    z.glow = z:CreateTexture(nil, "BACKGROUND")
    z.glow:SetPoint("TOPLEFT", -8, 8); z.glow:SetPoint("BOTTOMRIGHT", 8, -8); z.glow:SetTexture(Q.MEDIA .. "glow")
    z.ring = z:CreateTexture(nil, "OVERLAY")
    z.ring:SetAllPoints(); z.ring:SetTexture(Q.MEDIA .. "ring_face")
    if z.ring.SetSnapToPixelGrid then z.ring:SetSnapToPixelGrid(false); z.ring:SetTexelSnappingBias(0) end
    z.dot = z:CreateTexture(nil, "OVERLAY", nil, 2)
    z.dot:SetTexture(Q.MEDIA .. "knob_s"); z.dot:SetPoint("BOTTOMRIGHT", 1, -1); z.dot:SetSize(10, 10)
    z:SetScript("OnClick", function(b) GameTooltip:Hide(); if b.o and b.o.fn then b.o.fn() end end)
    z:SetScript("OnEnter", function(b) if b.o and b.o.enter then b.o.enter() end end)
    z:SetScript("OnLeave", function(b) if b.o and b.o.leave then b.o.leave() end end)
    return z
  end)
  f.o = o
  f:SetFrameLevel(self.lv + 10)
  f:SetPoint("TOPLEFT", self.body, "TOPLEFT", x, -y)
  f:SetSize(s, s)
  f.icon:SetTexture(icon)
  if f.icon.SetDesaturated then f.icon:SetDesaturated(o.dim and true or false) end
  f.icon:SetAlpha(o.dim and 0.75 or 1)
  f.ring:SetVertexColor(color[1], color[2], color[3], 1)
  f.glow:SetShown(o.sel and true or false)
  f.glow:SetVertexColor(color[1], color[2], color[3], 0.9)
  f.dot:SetShown(o.mark and true or false)
  local g = T.c.good
  f.dot:SetVertexColor(g[1], g[2], g[3], 1)
  return f
end
-- buttons next to each other, as many as fit, centered in w; what doesn't fit beside them on a line of its own; returns where it ends
local function buttonRow(c, x0, y, w, list, first)
  local at, total, n = {}, 0, 0
  for _, e in ipairs(list) do
    local bw = c:Button(0, -200, 0, 22, e[1], nil)
    if n > 0 and total + 6 + bw > w then break end
    n = n + 1; at[n] = bw; total = total + bw + (n > 1 and 6 or 0)
  end
  local x = x0 + max(0, floor((w - total) / 2))
  for i = 1, n do c:Button(x, y, min(at[i], w), 22, list[i][1], list[i][2], { tip = list[i][3], sel = first and i == 1 }); x = x + at[i] + 6 end
  if n < #list then local rest = {}; for i = n + 1, #list do rest[#rest + 1] = list[i] end; return buttonRow(c, x0, y + 26, w, rest, first) end
  return y + 22
end
local NODE = 30
-- the wheel at x, y on the board, w wide; info = { line, skill, cap, steps (the way), st (the page's state), middle = fn(board, w) }; returns its height
function PW.Draw(c, x, y, w, info)
  local R = floor(min(w, 420) / 2)
  local cx, cy = x + floor(w / 2), y + R
  local out = R - floor(NODE / 2) - 1                   -- the circle the round icons stand on
  local r1 = out - floor(NODE / 2) - 6                  -- the ring's outer edge
  local thick = 10
  local rm = r1 - thick / 2
  local inner = r1 - thick
  PW.last = { cx = cx, cy = cy, out = out, r1 = r1, inner = inner, nodes = {} }
  local skill, acc, line0 = info.skill, T.c.accent, T.c.line
  -- the ring: straight pieces, five points of skill each
  local PART = 5
  -- (each a little longer than its share: no wedge open on the outside)
  local more = math.tan(rad(SPAN / 300 * PART) / 2) * thick / 2
  local from, last                                      -- (the colours at the two ends)
  local function piece(a, b, col, alpha)
    from = from or col; last = col
    local t1, t2 = rad(angle(a)), rad(angle(b))
    local x1, y1, x2, y2 = cos(t1) * rm, sin(t1) * rm, cos(t2) * rm, sin(t2) * rm
    local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    if len < 0.01 then return end
    local ux, uy = (x2 - x1) / len * more, (y2 - y1) / len * more
    c:Line(cx + x1 - ux, cy + y1 - uy, cx + x2 + ux, cy + y2 + uy, col, alpha, thick, "band")
  end
  local function stepAt(v) for i, s in ipairs(info.steps or {}) do if v >= s.from and v < s.to then return i end end end
  local dark = { line0[1] * 0.75 + 0.03, line0[2] * 0.75 + 0.03, line0[3] * 0.75 + 0.03 }
  local a = 0
  while a < 300 do
    -- (cut where your skill or a step ends)
    local b = min(300, a + PART)
    if skill > a and skill < b then b = skill end
    for _, s in ipairs(info.steps or {}) do if s.to > a and s.to < b then b = s.to end end
    if b <= skill then piece(a, b, acc, 1)
    else
      local i = stepAt(a)
      if i then local k = i % 2 == 1 and 0.55 or 0.36; piece(a, b, { acc[1] * k, acc[2] * k, acc[3] * k }, 1) else piece(a, b, dark, 1) end
    end
    a = b
  end
  -- a round mark on the ring (sub: over the lines, which are 2)
  local function knob(t, s, col, sub)
    c:Icon(cx + cos(t) * rm - s / 2, cy + sin(t) * rm - s / 2, s, Q.MEDIA .. (s > 9 and "knob" or "knob_s"), nil, { color = col, sub = sub })
  end
  -- (round ends)
  for _, e in ipairs({ { 0, from }, { 300, last } }) do
    local t, s = rad(angle(e[1])), thick * 32 / 28
    c:Icon(cx + cos(t) * rm - s / 2, cy + sin(t) * rm - s / 2, s, Q.MEDIA .. "knob", nil, { color = e[2], sub = 1 })
  end
  -- the ranks
  for _, v in ipairs({ 75, 150, 225, 300 }) do
    local t = rad(angle(v))
    c:Line(cx + cos(t) * (inner - 5), cy + sin(t) * (inner - 5), cx + cos(t) * (r1 + 1), cy + sin(t) * (r1 + 1), "bg", 1, 1.8, "thin")
    c:Text(cx + cos(t) * (inner - 15) - 15, cy + sin(t) * (inner - 15) - 6, 30, tostring(v), 11, "dim", { center = true })
  end
  -- where you are
  if info.mine then
    local t = rad(angle(skill))
    knob(t, 17, "bg", 5); knob(t, 12, "text", 6)
  end
  -- the milestones
  local list = PW.List(info.line)
  local gap = math.deg(2 * math.asin(min(1, (NODE + 3) / 2 / out)))
  local at = PW.Spread(list, gap)
  local board
  for i, m in ipairs(list) do
    local t, ts = rad(at[i]), rad(angle(m.skill))
    local col = K.Qual(m.q)
    local nx, ny = cx + cos(t) * out, cy + sin(t) * out
    -- (a dot on the ring at its skill, and a line to the icon where that one stands right beside it: long ones would cross each other)
    knob(ts, 9, "bg", 3); knob(ts, 6, col, 4)
    if math.abs(at[i] - angle(m.skill)) < gap * 0.6 then
      c:Line(cx + cos(ts) * (r1 + 2), cy + sin(ts) * (r1 + 2), cx + cos(t) * (out - NODE / 2 + 2), cy + sin(t) * (out - NODE / 2 + 2), col, 0.8, 1.5, "thin")
    end
    PW.last.nodes[i] = { nx, ny }
    c:Node(nx - NODE / 2, ny - NODE / 2, NODE, m.icon, col, { sel = info.st.mark == m.key, mark = m.known, dim = not m.known and m.skill > skill,
      fn = function() info.st.mark = info.st.mark ~= m.key and m.key or nil; HB.Refresh() end,
      enter = function() PW.over = m.key; PW.Middle() end,
      leave = function() if PW.over == m.key then PW.over = nil; PW.Middle() end end })
  end
  -- the middle
  local side = floor((inner - 15) * math.sqrt(2) / 2) * 2   -- (the biggest square that keeps 15 from the ring at its corners)
  board = HB.Extra("wheel", function(cv)
    local f = CreateFrame("Frame", nil, cv.body)
    f.kit = T.Kit.New(f, side)
    f.kit.scroll:SetAllPoints(f); f.kit.nobar = true
    -- (the mouse wheel there moves the page)
    f.kit.scroll:SetScript("OnMouseWheel", function(_, d) cv:ScrollTo((cv.scroll:GetVerticalScroll() or 0) - d * 60) end)
    return f
  end)
  board:SetFrameLevel((c.lv or 1) + 14)
  board:ClearAllPoints()
  board:SetPoint("TOPLEFT", c.body, "TOPLEFT", cx - side / 2, -(cy - side / 2))
  board:SetSize(side, side)
  board.kit.w = side
  board.kit.body:SetWidth(side)
  PW.info, PW.board, PW.side = info, board, side
  -- (the buttons of the milestone you picked that have no room in there stand right under the wheel)
  local over = PW.over
  PW.over = nil; PW.Middle()
  local rest = PW.rest
  if over then PW.over = over; PW.Middle() end
  if not rest then return R * 2 end
  return buttonRow(c, x, y + R * 2 + 4, w, rest, false) - y
end
-- the middle again: the milestone under the mouse, the one you picked, or the step you're on
function PW.Middle()
  local info, b, w = PW.info, PW.board, PW.side
  if not (b and b:IsShown() and info) then return end
  local c = b.kit
  PW.rest = nil
  local m, picked
  for _, e in ipairs(PW.List(info.line)) do
    if e.key == PW.over then m = e end
    if e.key == info.st.mark then picked = e end
  end
  m = m or picked
  -- (drawn once to see how high it is, then in the middle)
  local function paint(draw)
    c:Begin()
    local h = draw(0)
    if h < w then c:Begin(); draw(floor((w - h) / 2)) end
    c:Finish(w)
    PW.tall = h
    return h
  end
  local function row(y, list) return buttonRow(c, 0, y, w, list, true) end
  if m then
    local text, buttons = m.get()
    local pinned = info.st.mark == m.key
    local n, size, rows = pinned and #buttons or 0, 12, 7
    local function draw(y)
      local col = K.Qual(m.q)
      local _, h = c:Text(0, y, w, m.name, 14, col, { wrap = true, center = true, lines = 2 }); y = y + h + 3
      c:Text(0, y, w, L("Skill %d", m.skill) .. (m.known and "  -  " .. L["you know it"] or info.mine and m.skill > info.skill and "  -  " .. L("%d to go", m.skill - info.skill) or ""), 12, m.known and "good" or "dim", { center = true }); y = y + 18
      if text ~= "" and (not m.known or info.line ~= 356) then _, h = c:Text(0, y, w, text, size, "text", { wrap = true, center = true, lines = rows }); y = y + h + 6 end
      if n > 0 then local l = {}; for i = 1, n do l[i] = buttons[i] end; y = row(y + 2, l)
      elseif not pinned then c:Text(0, y, w, L["Click to keep it here"], 11, "dim", { center = true }); y = y + 14 end
      return y
    end
    -- (too much for the middle: fewer buttons, then smaller words, then fewer lines of them)
    while paint(draw) > w do
      if n > 0 then n = n - 1 elseif size > 11 then size = 11 elseif rows > 3 then rows = rows - 1 else break end
    end
    if pinned and n < #buttons then PW.rest = {}; for i = n + 1, #buttons do PW.rest[#PW.rest + 1] = buttons[i] end end
    return
  end
  paint(function(y) return info.middle(c, w, y, row) end)
end
