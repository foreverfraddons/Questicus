-- Questicus gear guide: what to wear at level 60 and where to get it, for your class and role (user 2026-12-22: "Post 60
-- gearing guide tailored to each class, deep research for in depth class guides online, for quest, bis etc etc."; his
-- choice: every item ranked with Questicus' own weights, the ones class guides name too marked).
-- GearList.lua holds the lists; the percentage beside an item is worked out live against what you wear (Gear.lua).
-- Pages: "Plan" (what counts for you, the first steps at 60, your biggest upgrades, the dungeons that hold most of
-- them), "Before raids", "Raids", "PvP". A click on an item leads you to it: its quest, its dungeon, its vendor or - for a
-- crafted one - EyeKneed's shopping list.
local Q = Questicus
local L = Q.L
local T = Q.T
local D = Q.Data
local P = Q.Planner
local GL = Q.GearList
local GG = {}
Q.GearGuide = GG

local SLOTS = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger", "trinket",
  "onehand", "offhand", "twohand", "ranged", "relic" }
local SLOT_NAMES = { head = "Head", neck = "Neck", shoulder = "Shoulders", back = "Back", chest = "Chest", wrist = "Wrists",
  hands = "Hands", waist = "Waist", legs = "Legs", feet = "Feet", finger = "Rings", trinket = "Trinkets", onehand = "One-handed weapons",
  offhand = "Off hand", twohand = "Two-handed weapons", ranged = "Ranged", relic = "Relic" }
local PAGES = { { "plan", "Plan" }, { "pre", "Before raids" }, { "raid", "Raids" }, { "pvp", "PvP" } }
local PROF_NAME = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [186] = "Mining", [197] = "Tailoring",
  [202] = "Engineering", [333] = "Enchanting" }

local function side() local f = Q.player.faction; return (f == "H" or f == "Horde") and "H" or "A" end

-- ------------------------------------------------------------------ the lists, read once
local items                       -- [id] = { side = "A" / "H" / nil, src = { { kind, a, b }, ... } }
function GG.Item(id)
  if not items then
    items = {}
    for _, line in ipairs(GL.ITEMS) do
      for e in line:gmatch("[^|]+") do
        local i, sd, src = e:match("^(%d+)@?([AH]?)=(.*)$")
        if i then
          local r = { side = sd ~= "" and sd or nil, src = {} }
          for s in src:gmatch("[^;]+") do
            local k, a, b = s:match("^(%a)(%d*):?(%d*)")
            r.src[#r.src + 1] = { k, tonumber(a), tonumber(b), own = s:find("!", 1, true) ~= nil or nil }
          end
          items[tonumber(i)] = r
        end
      end
    end
  end
  return items[id]
end
-- the list for a role now: melee with two weapons in hand has one of its own (warriors)
local function listKey(role)
  local c = Q.player.class
  if role == "melee" and GL.BEST[c .. ":melee_dw"] and Q.Gear.DualWield() then return c .. ":melee_dw" end
  return c .. ":" .. role
end
-- { { id, named by guides }, ... } of a slot and page, for your side, best first
function GG.List(role, slot, page)
  local best = GL.BEST[listKey(role)]
  local s = best and best[slot] and best[slot][page]
  local out = {}
  for id, star in (s or ""):gmatch("(%d+)(%*?)") do
    id = tonumber(id)
    local r = GG.Item(id)
    if r and (not r.side or r.side == side()) then out[#out + 1] = { id, star ~= "" } end
  end
  return out
end
function GG.Role() return GG.role or Q.Gear:Role() end

-- ------------------------------------------------------------------ where an item comes from
local function factionName(id)
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
    if ok and type(d) == "table" and type(d.name) == "string" and not Q.Secret(d.name) then return d.name end
  end
  local n = D.db and D.db.rfac and D.db.rfac[id]
  return type(n) == "string" and n or L["a reputation"]
end
-- (ForeverDB doesn't have every raid boss and drop by name yet)
local function npcName(id)
  local n = D.db and D.db.npc[id]
  return n and n[1] and n[1] ~= "" and D:Name("c" .. id) or GL.NPC[id] or L["a boss"]
end
function GG.Name(id)
  local n = Q.GetItemInfo(id)
  if n then return n end
  local r = D.db and D.db.item[id]
  return r and r[1] and r[1] ~= "" and D:Name("i" .. id) or GL.NAME[id] or ("item " .. id)
end
local function areaName(id)
  local n = id and id > 0 and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
  if type(n) == "string" and n ~= "" then return n end
  local a = D.db and D.db.area and D.db.area[id]
  return type(a) == "table" and a[1] or nil
end
local STAND = { [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
function GG.SrcText(s)
  local k, a, b = s[1], s[2], s[3]
  if k == "q" then
    local i = Q.Quests:Info(a)
    return L("Quest: %s", (i and i.title) or D:Name("q" .. a))
  elseif k == "d" then
    local z = areaName(b)
    if a and a > 0 then return npcName(a) .. (z and (" - " .. z) or "") end
    return z and L("Drops in %s", z) or L["World drop"]
  elseif k == "c" then
    local pn = L[PROF_NAME[a] or "a profession"]
    return s.own and L("Crafted, only for the crafter: %s", pn) or L("Crafted: %s", pn)
  elseif k == "s" then return L["Dungeon Set 2"]
  elseif k == "r" then return factionName(a) .. " - " .. L[STAND[b] or "Friendly"]
  elseif k == "v" then return L("Sold by %s", npcName(a))
  elseif k == "p" then return L["PvP vendors"] end
end
-- is a source for your side? (a quest: by the races that can take it)
function GG.Mine(s)
  if s[1] == "v" then return not ((s[3] == 1 and side() == "H") or (s[3] == 2 and side() == "A")) end
  if s[1] == "q" then
    local x = D:QuestExtra(s[2])
    return x == nil or Q.Quests.RaceOK(x[1] or 0, Q.player.race, Q.player.faction)
  end
  return true
end
-- crafted, and only its crafter can wear it: the profession you'd need and don't have
function GG.OwnCraft(id)
  local r = GG.Item(id)
  local line
  for _, s in ipairs(r and r.src or {}) do
    if s[1] ~= "c" or not s.own then return nil end
    line = s[2]
  end
  local have = line and Q.Quests.Skills and Q.Quests.Skills()
  return line and not (have and have[line]) and line or nil
end
-- the sources that are for you, as text
function GG.Where(id)
  local r = GG.Item(id)
  local t = {}
  for _, s in ipairs(r and r.src or {}) do
    if GG.Mine(s) then
      local x = GG.SrcText(s)
      if x and #t < 2 then t[#t + 1] = x end
    end
  end
  return #t > 0 and table.concat(t, ", ") or L["Source not known yet"]
end

-- ------------------------------------------------------------------ how much better, now
-- worn: true; the gain in points and %; nil while the game loads it; false: nothing gained / can't be compared
-- (kept while a page is built: the Plan asks for the same items three times. An item the game never sends stops
-- counting as "loading" after a few tries)
local gains, asked = nil, {}
function GG.Gain(id)
  if gains and gains[id] then return unpack(gains[id], 1, 3) end
  local a, b, c0
  if Q.Gear.IsWornID(id) then a = "worn"
  else
    local c = Q.Gear.Compare(id, 60, false, GG.Role(), true)
    if c == nil then
      asked[id] = (asked[id] or 0) + 1
      if asked[id] > 12 then a = false end
    elseif not c or c.gain <= 0 then a = false
    else a, b, c0 = c.gain, c.pct, c.empty or c.zero end
  end
  if gains then gains[id] = { a, b, c0 } end
  return a, b, c0
end
-- a two-hander or something in each hand: the slots of the way that gains less are left out of the plan
local function skipHands(role)
  local function top(slot)
    for _, e in ipairs(GG.List(role, slot, "pre")) do
      local g = not GG.OwnCraft(e[1]) and GG.Gain(e[1])
      if type(g) == "number" then return g end
    end
    return 0
  end
  if top("twohand") > top("onehand") + top("offhand") then return { onehand = true, offhand = true } end
  return { twohand = true }
end
-- your biggest upgrades before raids, one per slot (two for rings and trinkets), most points first
local TWO = { finger = 2, trinket = 2 }
function GG.Next(most)
  local role, out, loading = GG.Role(), {}, false
  local skip = skipHands(role)
  for _, slot in ipairs(SLOTS) do
    local n = 0
    for _, e in ipairs(skip[slot] and {} or GG.List(role, slot, "pre")) do
      local g, pct, empty = GG.Gain(e[1])
      if type(g) == "number" and GG.OwnCraft(e[1]) then g = false end
      if g == nil then loading = true
      elseif type(g) == "number" and n < (TWO[slot] or 1) then
        n = n + 1
        out[#out + 1] = { id = e[1], star = e[2], slot = slot, gain = g, pct = pct, empty = empty }
      end
    end
  end
  table.sort(out, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
  for i = #out, (most or 6) + 1, -1 do out[i] = nil end
  return out, loading
end
-- the dungeons that hold upgrades for you: { area, points, items = { id, ... } }, best first (a slot counts once, its best)
function GG.Dungeons(most)
  local role, by, loading = GG.Role(), {}, false
  local skip = skipHands(role)
  for _, slot in ipairs(SLOTS) do
    local best = {}
    for _, e in ipairs(skip[slot] and {} or GG.List(role, slot, "pre")) do
      local g = GG.Gain(e[1])
      if g == nil then loading = true
      elseif type(g) == "number" then
        for _, s in ipairs(GG.Item(e[1]).src) do
          if s[1] == "d" and (s[3] or 0) > 0 and D:Dungeon(s[3]) then
            local b = best[s[3]]
            if not b or g > b[1] then best[s[3]] = { g, e[1] } end
          end
        end
      end
    end
    for area, b in pairs(best) do
      local r = by[area]
      if not r then r = { area = area, points = 0, items = {} }; by[area] = r end
      r.points = r.points + b[1]
      r.items[#r.items + 1] = b[2]
    end
  end
  local out = {}
  for _, r in pairs(by) do out[#out + 1] = r end
  table.sort(out, function(a, b) if a.points ~= b.points then return a.points > b.points end return a.area < b.area end)
  for i = #out, (most or 5) + 1, -1 do out[i] = nil end
  return out, loading
end

-- ------------------------------------------------------------------ the first steps at 60
-- { key, title, text, side, quests = first ones that fit you, done = quests that end it, way }
GG.STEPS = {
  { key = "xizzix", title = "Pix Xizzix in Booty Bay", way = { 1434, 28.4, 75.8 },
    text = "Every boss of a level 55+ dungeon gives a Tarnished Undermine Real once a day, the last one three. He sells rings, cloaks, belts, trinkets and relics for them - you can hold 250, so spend them." },
  { key = "set2", title = "Dungeon Set 2",      -- ("An Earnest Proposition": one per class, told apart by the bracers it asks for)
    class = { A = { DRUID = 84147, HUNTER = 84148, MAGE = 84149, PALADIN = 84150, PRIEST = 84151, ROGUE = 84152, WARLOCK = 84153,
        WARRIOR = 84154, SHAMAN = 97447 },
      H = { DRUID = 84155, HUNTER = 84156, MAGE = 84157, PRIEST = 84158, ROGUE = 84159, SHAMAN = 84160, WARLOCK = 84161,
        WARRIOR = 84162, PALADIN = 97411 } },
    text = "Your class set, upgraded piece by piece from level 58. You only need the bracers of the first set to start; the last pieces ask for Honored with the Argent Dawn." },
  { key = "ony", title = "The way to Onyxia", done = { 6502, 6602 },
    quests = { 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241, 4242, 4264, 4282, 4322, 6402, 6403, 6501, 6502,
      4903, 4941, 4974, 6566, 6567, 6568, 6569, 6570, 6582, 6583, 6584, 6585, 6601, 6602 },
    text = "A long chain through Blackrock Depths and Blackrock Spire. It ends with the Drakefire Amulet - without it in your bags you can't enter Onyxia's Lair. Barrow Deeps and Hyjal Summit need no such chain." },
  { key = "ubrs", title = "Key to Upper Blackrock Spire", quests = { 4742, 4743 }, done = { 4743 },
    text = "The Seal of Ascension: three gems from Lower Blackrock Spire bosses, then the flame of Emberstrife in Dustwallow Marsh. One key opens the door for the whole group." },
  { key = "scholo", title = "Key to Scholomance", quests = { 5505, 5511 }, done = { 5505, 5511 },
    text = "The Skeleton Key, from the Argent Dawn camps in the Plaguelands. One key opens the door for the whole group." },
}
-- the quest of a step you can do next, or is it done
function GG.StepState(s)
  local QS = Q.Quests
  for _, id in ipairs(s.done or {}) do if QS.done[id] then return "done" end end
  local list = s.quests or (s.class and { (s.class[side()] or {})[Q.player.class] }) or {}
  local first, begun
  for _, id in ipairs(list) do
    if QS.log[id] then return "log", id end
    if QS.done[id] then begun = true
    elseif not first and QS:Info(id) then first = id end
  end
  if first then return "open", first, begun end
  if begun then return "started" end
  return s.way and "way" or "none"
end

-- ------------------------------------------------------------------ leading you there
-- the route goes to this quest first (a second click keeps it so: Tracker's focus is a switch)
function GG.Focus(id)
  local S = Q.Party
  if Q.char.focus == id or (S and S.Asks and S.Asks() and S.SyncFocus and S.SyncFocus() == id) then
    Q:Print(L["The route goes there first already."])
    return
  end
  Q.Tracker:Focus(id)
end
function GG.Dungeon(area)
  P:DungeonMode(area)
  Q:Print(L("Dungeon mode: %s - the route does its quests, then takes you there.", areaName(area) or ""))
  if P.Paused() then Q:Print(L["Your route is paused - press Go on in the guide."]) end
end
function GG.Go(id)
  local r = GG.Item(id)
  local say
  for _, s in ipairs(r and r.src or {}) do
    local k, a, b = s[1], s[2], s[3]
    if k == "q" and GG.Mine(s) and Q.Quests:Info(a) and not Q.Quests.done[a] then
      GG.Focus(a)
      return "quest"
    elseif k == "s" then
      for _, st in ipairs(GG.STEPS) do
        local state, q = "none", nil
        if st.key == "set2" then state, q = GG.StepState(st) end
        if q then GG.Focus(q); return "quest" end
      end
    elseif k == "d" and b and b > 0 and D:Dungeon(b) then
      GG.Dungeon(b)
      return "dungeon"
    elseif k == "v" and not ((b == 1 and side() == "H") or (b == 2 and side() == "A")) then
      local p = D:Points("c" .. a)[1]
      if p and GG.WayTo(p, D:Name("c" .. a)) then return "vendor" end
    elseif k == "c" then
      if not GG.OwnCraft(id) and GG.Shop(id, b) then return "craft" end
      if not s.own then say = GG.SrcText(s) end
    end
  end
  Q:Print(say and (say .. " - " .. L["have it made, or look in the auction house."]) or GG.Where(id))
  return nil
end
-- the arrow to a spot, like /way
function GG.WayTo(p, name)
  local m, x, wy = D:MapPos(p)
  return m ~= nil and GG.WayMap(m, x, wy, name)
end
function GG.WayMap(m, x, wy, name)
  if not (Q.Way and Q.Way.Lead) then return false end
  Q.Way.queue = {}
  return Q.Way.Lead({ m = m, x = x, y = wy, name = name })
end
-- a crafted item's materials on EyeKneed's shopping list: once an item (a second click adds nothing; another item that
-- needs the same thing adds its own)
local shopped = {}
function GG.Shop(id, spell)
  local E = _G.EyeKneed
  local rec = D.db and D.db.recipe and D.db.recipe[spell]
  if not (E and E.Shop and E.Shop.Add and rec and type(rec.re) == "table") then return false end
  if shopped[id] then
    Q:Print(L("%s: its materials are on EyeKneed's shopping list already.", GG.Name(id)))
    return true
  end
  local n = 0
  for item, count in pairs(rec.re) do
    if type(count) == "number" and count > 0 and pcall(E.Shop.Add, item, count, true) then n = n + 1 end
  end
  if n == 0 then return false end
  shopped[id] = true
  Q:Print(L("%s: %d materials put on EyeKneed's shopping list.", GG.Name(id), n))
  return true
end

-- ------------------------------------------------------------------ the window
local win
local W, H = 470, 560
local page = "plan"
local rows, nRow = {}, 0
local QUAL = { [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }
local function newRow(i)
  local r = CreateFrame("Button", nil, win.body)
  r.hl = r:CreateTexture(nil, "HIGHLIGHT")
  r.hl:SetAllPoints()
  r.hl:SetColorTexture(1, 1, 1, 0.07)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(26, 26)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.icon:SetPoint("LEFT", 6, 0)
  r.name = T.Text(r, 12, T.c.text)
  r.name:SetWordWrap(false)
  r.sub = T.Text(r, 10, T.c.dim)
  r.val = T.Text(r, 12, T.c.gold)
  r.val:SetPoint("RIGHT", -8, 0)
  r.val:SetJustifyH("RIGHT")
  r:RegisterForClicks("AnyUp")
  r:SetScript("OnEnter", function(self)
    if self.item then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. self.item)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(GG.Where(self.item), 0.8, 0.8, 0.8, true)
      if self.star then GameTooltip:AddLine(L["* = class guides or simulator sets pick it for this role too"], T.c.gold[1], T.c.gold[2], T.c.gold[3], true) end
      GameTooltip:AddLine(L["Click: lead me to it. Right-click: why it's better. Shift-click: link it."], 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    elseif self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      for k, l in ipairs(self.tip) do GameTooltip:AddLine(l, k == 1 and 1 or 0.8, k == 1 and 0.82 or 0.8, k == 1 and 0 or 0.8, true) end
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnClick", function(self, btn)
    if self.item then
      if IsShiftKeyDown and IsShiftKeyDown() then
        local link = select(2, Q.GetItemInfo(self.item))
        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
      elseif btn == "RightButton" then if Q.GearWhy then Q.GearWhy:Show(self.item, GG.Role()) end
      else GG.Go(self.item) end
    elseif self.fn then self.fn() end
  end)
  rows[i] = r
  return r
end
-- one line: kind "head" (a heading), "text" (wrapped), "row" (icon, name, sub, value)
local y = 0
local function line(kind, name, sub, val, icon)
  nRow = nRow + 1
  local r = rows[nRow] or newRow(nRow)
  r.item, r.star, r.tip, r.fn = nil, nil, nil, nil
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", 0, -y)
  r:SetPoint("TOPRIGHT", 0, -y)
  r.icon:SetShown(icon ~= nil)
  if icon then r.icon:SetTexture(icon) end
  r.name:ClearAllPoints(); r.sub:ClearAllPoints()
  local left = icon and 40 or 8
  local h
  r.name:SetWordWrap(kind == "text")
  r.sub:SetWordWrap(false)
  r.val:SetText(val or "")
  r.sub:SetText(sub or "")
  r.name:SetText(name)
  if kind == "row" then
    h = 34
    r.name:SetPoint("TOPLEFT", left, -4); r.name:SetPoint("TOPRIGHT", r, "TOPRIGHT", -92, -4)
    r.sub:SetPoint("BOTTOMLEFT", left, 4); r.sub:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -92, 4)
    r.name:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
  elseif kind == "head" then
    h = 24
    r.name:SetPoint("BOTTOMLEFT", 6, 4); r.name:SetPoint("BOTTOMRIGHT", -6, 4)
    r.name:SetTextColor(T.c.gold[1], T.c.gold[2], T.c.gold[3])
  else
    r.name:SetPoint("TOPLEFT", left, -3)
    r.name:SetWidth(W - 40)
    r.name:SetTextColor(T.c.dim[1], T.c.dim[2], T.c.dim[3])
    h = math.max(16, (r.name:GetStringHeight() or 12) + 6)
  end
  r:EnableMouse(kind == "row")
  r:SetHeight(h)
  r:Show()
  y = y + h
  return r
end
local function itemRow(id, star, showSlot)
  local name, link, q = Q.GetItemInfo(id)
  if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  local rec = D:Item(id)
  q = q or (rec and rec[2]) or 3
  local g, pct, empty = GG.Gain(id)
  local val = ""
  if g == "worn" then val = Q.Color(T.HEX.good, L["you wear it"])
  elseif g == nil then val = "..."
  elseif g then val = "|cff7fdc5a" .. (empty and L["new"] or ("+%.0f%%"):format(math.min(999, pct))) .. "|r" end
  local r = line("row", ("|cff%s%s|r%s"):format(QUAL[q] or "ffffff", name or GG.Name(id), star and "  |cffffd100*|r" or ""),
    (showSlot and (L[SLOT_NAMES[showSlot]] .. "  -  ") or "") .. GG.Where(id), val, C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
  r.item, r.star = id, star
  return g == nil
end

local function countsText(role)
  -- the stats worth most for a typical amount on an item, and the caps
  local w = Q.Gear:Weights(role)
  local typical = { STR = 20, AGI = 20, STA = 20, INT = 20, SPI = 15, AP = 40, RAP = 40, SP = 25, HEAL = 45, CRIT = 1, HIT = 1, HASTE = 10,
    EXP = 1, MP5 = 6, DEF = 8, DODGE = 1, PARRY = 1, BLOCKPCT = 2, BLOCK = 20, ARMOR = 100 }
  local t = {}
  for k, n in pairs(typical) do if (w[k] or 0) > 0 then t[#t + 1] = { k, w[k] * n } end end
  table.sort(t, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  local names = {}
  for i = 1, math.min(5, #t) do names[i] = L[Q.Gear.STAT_NAMES[t[i][1]] or t[i][1]] end
  return table.concat(names, ", ")
end
function GG.Build()
  nRow, y = 0, 0
  gains = {}
  local role = GG.Role()
  local loading = false
  if page == "plan" then
    line("head", L["What counts for you"])
    line("text", L("Best stats on gear: %s.", countsText(role)))
    local GW = Q.GearWeights
    local cap = GW.HitCap(Q.player.class, role, 60)
    if cap > 0 then line("text", L("Against raid bosses hit from gear counts in full up to %d%%; get it from the pieces you'd wear anyway.", cap)) end
    line("head", L["Your biggest upgrades before raids"])
    local list, l1 = GG.Next(6)
    loading = l1
    for _, e in ipairs(list) do if itemRow(e.id, e.star, e.slot) then loading = true end end
    if #list == 0 then line("text", l1 and L["Loading items..."] or L["Nothing on the list beats what you wear - time for raids."]) end
    line("head", L["Dungeons that hold most for you"])
    local dl, l2 = GG.Dungeons(5)
    loading = loading or l2
    for _, d in ipairs(dl) do
      local names = {}
      for k = 1, math.min(3, #d.items) do names[k] = GG.Name(d.items[k]) end
      local r = line("row", areaName(d.area) or "?", L("%d upgrades: %s", #d.items, table.concat(names, ", ")), "", "Interface\\Icons\\INV_Misc_Key_14")
      r.tip = { areaName(d.area) or "?" }
      for _, id in ipairs(d.items) do r.tip[#r.tip + 1] = GG.Name(id) .. " - " .. GG.Where(id) end
      r.tip[#r.tip + 1] = L["Click: dungeon mode for it"]
      r.fn = function() GG.Dungeon(d.area) end
    end
    if #dl == 0 and not l2 then line("text", L["No dungeon drop beats what you wear."]) end
    line("head", L["First steps at level 60"])
    for _, s in ipairs(GG.STEPS) do
      local st, id, begun = GG.StepState(s)
      if st and st ~= "none" then
        local val = st == "done" and Q.Color(T.HEX.good, L["done"]) or (st == "log" or st == "started" or begun) and Q.Color(T.HEX.gold, L["started"]) or ""
        local r = line("row", L[s.title], L[s.text], val, st == "done" and "Interface\\Icons\\INV_Misc_Note_01" or "Interface\\Icons\\INV_Misc_Note_02")
        r.tip = { L[s.title], L[s.text], id and L["Click: the route goes there first"] or s.way and L["Click: the arrow leads you there"] or nil }
        r.fn = function()
          if (st == "open" or st == "log") and id then GG.Focus(id)
          elseif s.way then GG.WayMap(s.way[1], s.way[2] / 100, s.way[3] / 100, L[s.title]) end
        end
      end
    end
  else
    line("text", page == "raid" and L["What the open raids drop: Barrow Deeps (10 players), Hyjal Summit (20) and Onyxia's Lair (40)."]
      or page == "pvp" and L["What honor and battleground reputations buy."]
      or L["Dungeons, quests, crafting, reputations and vendors - everything you can get without a raid. Best first for your role; * = class guides or simulator sets pick it too."])
    for _, slot in ipairs(SLOTS) do
      local l = GG.List(role, slot, page)
      if #l > 0 then
        line("head", L[SLOT_NAMES[slot]])
        for _, e in ipairs(l) do if itemRow(e[1], e[2]) then loading = true end end
      end
    end
  end
  for i = nRow + 1, #rows do rows[i]:Hide() end
  win.body:SetHeight(math.max(1, y))
  GG.loading = loading
  gains = nil
end
function GG.Refresh()
  if not (win and win:IsShown()) then return end
  GG.Build()
  local roles = Q.Gear.ROLES[Q.player.class] or {}
  win.role:SetText(L[Q.Gear.ROLE_NAMES[GG.Role()] or GG.Role()])
  win.role:SetShown(#roles > 1)
  for _, b in ipairs(win.tabs) do b.label:SetTextColor(unpack(b.key == page and T.c.gold or T.c.dim)) end
end
function GG.Page(key)
  page = key
  if win then win.scroll:SetVerticalScroll(0) end
  GG.Refresh()
end
function GG.Show()
  if not win then
    win = T.Window("QuesticusGearGuide", W, H, "Gear guide", nil)
    win.tabs = {}
    local x = 10
    for i, p in ipairs(PAGES) do
      local b = T.Button(win, p[2], 84, 22)
      b.key = p[1]
      b:SetPoint("TOPLEFT", x, -32)
      b:SetScript("OnClick", function() GG.Page(p[1]) end)
      win.tabs[i] = b
      x = x + 88
    end
    win.role = T.Button(win, "", 96, 22)
    win.role:SetPoint("TOPRIGHT", -10, -32)
    win.role.tip = "The role the lists are for - click for the next one your class can play."
    win.role:SetScript("OnClick", function()
      local roles = Q.Gear.ROLES[Q.player.class] or {}
      local at = 1
      for i, r in ipairs(roles) do if r == GG.Role() then at = i end end
      GG.role = roles[at % #roles + 1]
      GG.Refresh()
    end)
    win.scroll = CreateFrame("ScrollFrame", nil, win)
    win.scroll:SetPoint("TOPLEFT", 8, -60)
    win.scroll:SetPoint("BOTTOMRIGHT", -8, 10)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(W - 16, 1)
    win.scroll:SetScrollChild(win.body)
    win.scroll:EnableMouseWheel(true)
    win.scroll:SetScript("OnMouseWheel", function(self, d)
      local max = math.max(0, (win.body:GetHeight() or 0) - (self:GetHeight() or 0))
      self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - d * 60)))
    end)
  end
  if Q.Bosses and Q.Bosses.Front then Q.Bosses.Front(win) else win:Show() end
  GG.Refresh()
end
function GG.Toggle() if win and win:IsShown() then win:Hide() else GG.Show() end end
-- items load one by one: redrawn once a second while any are missing; new gear, a new role: at once
local function again() Q.Throttle("gearguide", 1, GG.Refresh) end
Q:On("GET_ITEM_INFO_RECEIVED", function() if GG.loading then again() end end)
Q:On("PLAYER_EQUIPMENT_CHANGED", function() if win and win:IsShown() then again() end end)
Q:On("QC_QUESTS_CHANGED", function() if win and win:IsShown() then again() end end)
Q:On("QC_PREFS_CHANGED", function() GG.role = nil; if win and win:IsShown() then again() end end)
Q:Command("bis", "the gear guide: what to wear at level 60 for your class and role, and where to get it", function() GG.Toggle() end)
