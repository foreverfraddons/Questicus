-- Crafted gear in the gearing guide (user 2026-12-23: "should have an option to obtain the pattern from auction house and be more clear its a
-- pattern ... if it is a pattern and the user doesn't have that profession ... those items should just point to auction house or not be
-- suggested unless found in an auction house scan"). With the profession: you can make it, a trainer teaches it, or you need its pattern,
-- with every way to get that. Without: only the finished item, from the auction house.
local Q = Questicus
local L = Q.L
local D, GG, PG = Q.Data, Q.GearGuide, Q.ProfGuide
local floor = math.floor
local PROF = { [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting" }
-- (raids that aren't open: nobody brings a pattern out of them)
local SHUT = { [409] = true, [469] = true, [309] = true, [509] = true, [531] = true, [533] = true }

-- was the auction house read as a whole, so that "not there" says something? (looked at again every few seconds)
local scanned, at, house = false, -10, nil
function GG.Scanned()
  local t = GetTime and GetTime() or 0
  if t - at > 5 then local _, key = PG.LastScan()
    house = key and _G.EyeKneedCollect.ah[key] or nil
    scanned, at = house ~= nil, t
  end
  return scanned
end
GG.looks = 0      -- (counts the looks at the auction house: other prices, another plan)
function GG.Rescan() at = -10; GG.looks = GG.looks + 1; GG.Stale() end
-- its price at the last look, or nil: none was for sale
-- (your own auction house's list, when it was read; Auctionator's price else)
function GG.OnSale(item)
  if GG.Scanned() then
    local s = type(house.items) == "table" and house.items[item]
    local m = type(s) == "table" and tonumber(s.min)
    return m and m > 0 and m or nil
  end
  local p, how = PG.Price(item)
  return how == "auction" and p or nil
end
-- can it be sold at all? (a pattern bound to who picks it up can't)
local function sellable(item)
  local f = C_Item and C_Item.GetItemInfo or GetItemInfo
  local ok, bind = pcall(function() return (select(14, f(item))) end)
  return not (ok and bind == 1)
end
GG.Sellable = sellable
function GG.LineName(line) return line and PROF[line] and L[PROF[line]] or "" end
-- (whether a pattern can be sold is known once the game has sent it: asked for when its row is drawn)
local asked = {}
local function ask(item)
  if asked[item] or not (C_Item and C_Item.RequestLoadItemDataByID) then return end
  asked[item] = true
  pcall(C_Item.RequestLoadItemDataByID, item)
end
-- what a crafted source is for you: { line, name = the profession, spell, rec, state, pattern }
-- state: "known", "trainer" (one teaches it), "pattern", "lost" (nothing known about how to learn it), "none" (not your profession)
function GG.CraftOf(s)
  local line, spell = s[2], s[3]
  local have = Q.Quests.Skills and Q.Quests.Skills() or {}
  local rec = spell and D.db and D.db.recipe and D.db.recipe[spell]
  local c = { line = line, name = L[PROF[line] or "a profession"], spell = spell, rec = rec, own = s.own, state = "none" }
  if not (line and have[line]) then return c end
  local how = rec and PG.Learn(spell, rec) or spell and PG.Known(spell) and "known"
  c.pattern = rec and rec.i and rec.i[1] or nil
  -- (the skill it takes, when yours is lower)
  local need = rec and PG.SkillAt(spell, rec)
  if need and need > (tonumber(have[line]) or need) then c.name = c.name .. " " .. need end
  if how ~= "known" and c.pattern then ask(c.pattern) end
  if how == "known" then c.state = "known" elseif how == "trainer" then c.state = "trainer" elseif c.pattern then c.state = "pattern" else c.state = "lost" end
  return c
end
-- the item's own crafted source, when that is what it's shown with
function GG.CraftSource(id)
  for _, s in ipairs((GG.Item(id) or {}).src or {}) do if s[1] == "c" then return s end end
end
function GG.CraftText(s)
  local c = GG.CraftOf(s)
  if c.state == "known" then return L("You can craft it (%s)", c.name)
  elseif c.state == "trainer" then return L("You can craft it once a trainer taught you (%s)", c.name)
  elseif c.state == "pattern" then return L("Needs %s (%s)", GG.Name(c.pattern), c.name)
  elseif c.state == "lost" then return L("Crafted: %s", c.name)
  elseif s.own then return L("Crafted, only for the crafter: %s", c.name) end
  local p = s.id and GG.OnSale(s.id)
  if p then return L("Auction house: about %s", PG.Coin(p)) end
  if GG.Scanned() then return L("Crafted (%s), none for sale at the last scan", c.name) end
  return L("Auction house (crafted: %s)", c.name)
end
-- the word on its button
function GG.CraftWord(s)
  local c = GG.CraftOf(s)
  if c.state == "pattern" then return L["Get pattern"] elseif c.state == "trainer" then return L["Trainer"] elseif c.state == "none" and not s.own then return L["Buy"] end
  return L["Materials"]
end

local function nearest(key)
  local here, best, bd = D:PlayerPos(), nil, nil
  for _, p in ipairs(D:Points(key)) do
    if (p.i == 0 or p.i == 1) then local d = here and D.Dist(here, p) or 0; if not bd or d < bd then best, bd = p, d end end
  end
  return best
end
local function wayTo(key) local p = nearest(key); return p and GG.WayTo(p, D:Name(key)) or false end
-- every way to get a pattern: { { text, tip, fn -> what was done }, ... }, the surest first
function GG.PatternWays(item)
  local out = {}
  local function add(text, fn, tip) out[#out + 1] = { text, tip or nil, fn } end
  if sellable(item) then
    local p = GG.OnSale(item)
    add(p and L("Auction house: about %s", PG.Coin(p)) or L["Auction house"], function() return GG.Shopping(item, 1) and "shop" or nil end,
      p and L["Puts the pattern on EyeKneed's shopping list"] or GG.Scanned() and L["None was for sale at the last scan. Puts the pattern on EyeKneed's shopping list"] or L["Puts the pattern on EyeKneed's shopping list"])
  end
  local fac, stand = Q.Farm.RepOf(item)
  local cost, npc = PG.Vendor(item)
  if fac and Q.Farm.ToGo(fac, stand) > 0 then add(Q.Farm.RepText(item), function() Q.Farm.Rep(fac, stand, item); return "rep" end)
  elseif npc then add(L("Sold by %s", D:Name("c" .. npc)) .. (cost and ", " .. PG.Coin(cost) or ""), function() return wayTo("c" .. npc) and "vendor" or nil end) end
  local drops = {}
  for _, s in ipairs(Q.Collectibles.Sources(item)) do
    if s.kind == "quest" then
      if not Q.Quests.done[s.quest] then add(L("Quest: %s", (Q.Quests:Info(s.quest) or {}).title or "?"), function() GG.Focus(s.quest); return "quest" end) end
    elseif s.kind ~= "vendor" then
      local p = D:Points(s.key)[1]
      -- (somebody with a known place, not in a raid that isn't open; who sells it isn't who drops it)
      if p and not SHUT[p.i] and s.key ~= "c" .. tostring(npc) then drops[#drops + 1] = { key = s.key, chance = tonumber(s.chance) or 0, dungeon = p.dungeon } end
    end
  end
  table.sort(drops, function(a, b) if a.chance ~= b.chance then return a.chance > b.chance end return a.key < b.key end)
  for i = 1, math.min(2, #drops) do
    local d = drops[i]
    add(L("Drops from %s", D:Name(d.key) or "?") .. (d.chance > 0 and " (" .. Q.Bosses.Percent(d.chance) .. ")" or ""), function()
      if d.dungeon and D:Dungeon(d.dungeon) then GG.Dungeon(d.dungeon); return "dungeon" end
      return wayTo(d.key) and "way" or nil
    end)
  end
  return out
end
-- a list to choose from where the mouse is
local spot
local function choose(items)
  if not spot then spot = CreateFrame("Frame", nil, UIParent); spot:SetSize(20, 4) end
  local x, y = 0, 0
  if GetCursorPosition then x, y = GetCursorPosition() end
  local k = UIParent:GetEffectiveScale() or 1
  spot:ClearAllPoints(); spot:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / k + 60, y / k - 4); spot:Show()
  if Q.RunWindow.pop then Q.RunWindow.pop:Hide() end
  Q.RunWindow.Popup(spot, items)
  -- (over the gear guide's own window too, which comes to the front of its layer)
  Q.RunWindow.pop:Raise()
end
GG.Choose = choose
-- a click on a crafted item; returns what was done: "craft" (its materials), "shop" (the item itself), "pattern" (asked how), "trainer", nil
function GG.CraftGo(id, s)
  local c = GG.CraftOf(s)
  if c.state == "none" then
    if GG.LeftOut(s[2], s.own, id) then return nil end
    return GG.Shopping(id, 1) and "shop" or nil
  elseif c.state == "trainer" then
    local best, bd
    local here = D:PlayerPos()
    for _, npc in ipairs(c.rec.t or {}) do
      if D:Faction(npc) ~= (Q.player.faction == "A" and "H" or "A") then
        local p = nearest("c" .. npc)
        local d = p and here and D.Dist(here, p) or p and 0
        if d and (not bd or d < bd) then best, bd = npc, d end
      end
    end
    if best and wayTo("c" .. best) then return "trainer" end
  elseif c.state == "pattern" then
    local items = {}
    for _, w in ipairs(GG.PatternWays(c.pattern)) do
      items[#items + 1] = { w[1], w[2], function()
        local before = Q.Hub.ListNow and Q.Hub.ListNow()
        if w[3]() == "shop" and Q.Hub.Shown() then Q.Hub.ShowList(before, c.pattern) end
        Q.Hub.Soon()
      end }
    end
    items[#items + 1] = { L["Only the materials"], L["Puts them on EyeKneed's shopping list"], function()
      local before = Q.Hub.ListNow and Q.Hub.ListNow()
      if GG.Shop(id, c.spell) and Q.Hub.Shown() then Q.Hub.ShowList(before, Q.Hub.MatsOf(c.spell), GG.Name(id)) end
      Q.Hub.Soon()
    end }
    Q:Print(GG.Name(id) .. ": " .. GG.CraftText(s))
    choose(items)
    return "pattern"
  end
  return GG.Shop(id, c.spell) and "craft" or nil
end
-- is a crafted item left out: another trade's, and only for its crafter or not for sale when the auction house was read? The profession
function GG.LeftOut(line, own, id)
  local have = Q.Quests.Skills and Q.Quests.Skills() or {}
  if have[line] or Q.Gear.IsWornID(id) or GG.Have(id) then return nil end
  if own or GG.Scanned() and not GG.OnSale(id) then return line end
end
function GG.LeftText(n)
  if n == 1 then return L["1 crafted item isn't shown: its profession isn't yours, and only its crafter can wear it or none was for sale at the last auction house scan."] end
  return L("%d crafted items aren't shown: their professions aren't yours, and only their crafter can wear them or none was for sale at the last auction house scan.", n)
end
