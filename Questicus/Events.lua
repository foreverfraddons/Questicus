-- Questicus events: holiday / world-event quests (Darkmoon Faire, Hallow's End, Winter Veil, Scourge
-- Invasion ...). They stay out of the normal route; "event mode" (the calendar button on the guide's
-- title bar) routes every quest of one event you can still do. Options > Questing "Events that are on
-- now in my normal route" (prefs.seasonal) brings a running event's quests into the normal route.
local Q = Questicus
local L = Q.L
local D, QS = Q.Data, Q.Quests

local EV = {}
Q.Events = EV

-- the events, in calendar order. gev = ForeverDB gevent ids (creatures that only spawn during it),
-- sort = quest categories (qx[11]), hol = the game's holiday names (dates), words = title words for
-- quests in the generic "Seasonal" / "Special" categories, dur = hours when the calendar gives none
EV.LIST = {
  { key = "lunar", name = "Lunar Festival", icon = "Interface\\Icons\\INV_Misc_ElvenCoins",
    gev = { 7, 43 }, sort = { [-366] = 1 }, hol = { ["Lunar Festival"] = 1 }, words = { "Lunar", "Elder" } },
  { key = "love", name = "Love is in the Air", icon = "Interface\\Icons\\INV_ValentinesCandy",
    gev = { 8, 110, 111, 112, 113, 114, 115 }, sort = { [-376] = 1 }, hol = { ["Love is in the Air"] = 1 },
    words = { "Love is in the Air", "Valentine", "Adoration", "Admirer" } },
  { key = "noblegarden", name = "Noblegarden", icon = "Interface\\Icons\\INV_Egg_03",
    gev = { 9, 28 }, sort = { [-374] = 1 }, hol = { ["Noblegarden"] = 1 }, words = { "Noblegarden" }, dur = 168 },
  { key = "children", name = "Children's Week", icon = "Interface\\Icons\\INV_Misc_Bag_10",
    gev = { 10 }, sort = { [-1002] = 1 }, hol = { ["Children's Week"] = 1 },
    words = { "Children's Week", "Orphan", "Autograph", "Hoofprint", "Warden of the", "Lordaeron Throne Room",
      "Malfurion's Signet", "Thrall", "Cairne", "Bough of the Eternals", "Spooky Lighthouse", "Ride to Thunder Bluff",
      "Ride to the Undercity", "Ride to Orgrimmar", "Ironforge Library", "Stormwind Zoo", "Down at the Docks",
      "Gateway to the Frontier", "You Scream, I Scream", "Stonewrought Dam" } },
  { key = "midsummer", name = "Midsummer Fire Festival", icon = "Interface\\Icons\\Spell_Fire_Fire",
    gev = { 1 }, sort = { [-369] = 1 }, hol = { ["Midsummer Fire Festival"] = 1 }, words = { "Midsummer", "Fire Festival", "Ribbon" } },
  { key = "fishing", name = "Stranglethorn Fishing Extravaganza", icon = "Interface\\Icons\\INV_Fishingpole_02",
    gev = { 14, 15, 40 }, hol = { ["Stranglethorn Fishing Extravaganza"] = 1 }, words = { "Fishing Extravaganza" } },
  { key = "harvest", name = "Harvest Festival", icon = "Interface\\Icons\\INV_Misc_Food_11",
    gev = { 11 }, sort = { [-1005] = 1 }, hol = { ["Harvest Festival"] = 1 }, words = { "Harvest Festival" }, dur = 168 },
  { key = "brewfest", name = "Brewfest", icon = "Interface\\Icons\\INV_Drink_04",
    sort = { [-370] = 1 }, hol = { ["Brewfest"] = 1 }, words = { "Brewfest" } },
  { key = "hallows", name = "Hallow's End", icon = "Interface\\Icons\\INV_Misc_Bag_28_Halloween",
    gev = { 12 }, sort = { [-1003] = 1 }, hol = { ["Hallow's End"] = 1 },
    words = { "Hallow", "Wickerman", "Headless", "Candy", "Costume", "Masquerade", "Forsaken Revenge",
      "Clucking for a Mint", "Gumdrop", "Marzipan", "Nougat", "Bubbling Cauldron" } },
  { key = "pilgrim", name = "Pilgrim's Bounty", icon = "Interface\\Icons\\INV_Misc_Food_15",
    sort = { [-375] = 1 }, hol = { ["Pilgrim's Bounty"] = 1 }, words = { "Pilgrim" } },
  { key = "winterveil", name = "Feast of Winter Veil", icon = "Interface\\Icons\\INV_Holiday_Christmas_Present_01",
    gev = { 2, 21 }, sort = { [-1001] = 1 }, hol = { ["Feast of Winter Veil"] = 1 },
    words = { "Winter Veil", "Greatfather", "Great-father", "Smokywood", "Metzen", "Wondervolt", "Winter Wonder",
      "Wrapped Present", "Shaken Gift", "Ticking Present", "Festive Gift" } },
  { key = "darkmoon", name = "Darkmoon Faire", icon = "Interface\\Icons\\INV_Misc_Ticket_Darkmoon_01",
    gev = { 4, 5, 23, 24, 26 }, sort = { [-364] = 1 }, hol = { ["Darkmoon Faire"] = 1 }, words = { "Darkmoon" } },
  { key = "scourge", name = "Scourge Invasion", icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    gev = { 17, 81, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 129, 130 }, sort = { [-368] = 1 }, words = { "Scourge Invasion" } },
  { key = "elemental", name = "Elemental Invasion", icon = "Interface\\Icons\\Spell_Fire_Volcano",
    gev = { 13, 68, 69, 70, 71, 72, 73, 74, 75 }, words = { "Elemental Invasion" } },
  { key = "other", name = "Other events", icon = "Interface\\Icons\\INV_Misc_Note_01" },
}
EV.BY = {}
local GEV = {}
for _, e in ipairs(EV.LIST) do
  EV.BY[e.key] = e
  for _, g in ipairs(e.gev or {}) do GEV[g] = e.key end
end
-- the generic holiday categories: their quests are sorted into an event by their title
local GENERIC = { [-22] = 1, [-284] = 1 }
EV.GENERIC = GENERIC

local cache = {}
local function eventOfKeys(list)
  local nev = D.db and D.db.nevent
  if not (list and nev) then return nil end
  for _, k in ipairs(list) do
    if type(k) == "string" and k:sub(1, 1) == "c" then
      for _, g in ipairs(nev[tonumber(k:sub(2))] or {}) do
        if GEV[g] then return GEV[g] end
      end
    end
  end
end
local function byWords(title)
  if not title then return nil end
  for _, e in ipairs(EV.LIST) do
    for _, w in ipairs(e.words or {}) do
      if title:find(w, 1, true) then return e.key end
    end
  end
end

-- somebody who is only there while an event runs, and none of his is running now (one nobody can tell the time of: away)
function EV.Away(npc)
  local l = D.db and D.db.nevent and D.db.nevent[npc]
  if not l then return false end
  for _, g in ipairs(l) do if GEV[g] and EV.Active(GEV[g]) then return false end end
  return true
end
-- the event a quest belongs to (nil = an ordinary quest)
function EV.Of(id)
  local c = cache[id]
  if c ~= nil then return c or nil end
  -- library books and secrets have their own route rules (Books.lua, Secrets.lua)
  if (Q.Books and Q.Books.Handles and Q.Books.Handles(id)) or (Q.Secrets and Q.Secrets.Is and Q.Secrets.Is(id)) then
    cache[id] = false
    return nil
  end
  local key
  local x = D:QuestExtra(id)
  local sort = x and x[11]
  if sort then
    for _, e in ipairs(EV.LIST) do if e.sort and e.sort[sort] then key = e.key; break end end
  end
  -- its giver / ender is only around during an event
  key = key or eventOfKeys(D.db and D.db.qg and D.db.qg[id]) or eventOfKeys(D:Enders(id))
  if not key and sort and GENERIC[sort] then
    local q = D:Quest(id)
    key = byWords(q and q[1]) or "other"
  end
  cache[id] = key or false
  return key
end
function EV.Reset() wipe(cache); EV.counts = nil end
-- the presents under the Winter Veil trees open on December 25 (realm calendar) - before that their quests can't
-- be taken (bug job T-0029: "Several of the gift quests from under the tree in Ironforge are locked until closer to
-- Christmas"): A Carefully Wrapped Present, A Gently Shaken Gift (two), A Gaily Wrapped Present, A Ticking Present,
-- A Festive Gift
EV.GIFTS = { [8744] = true, [8767] = true, [8768] = true, [8769] = true, [8788] = true, [8803] = true }
-- Season of Discovery's own versions of two quests are in the game's data, too, five levels and more below the real ones (25 for 30 and 40),
-- from its own Wulmort Jinglepocket and Kaymard Copperpinch, who aren't in WoW: Forever (bug job T-0043: at level 29 the guide sent a hunter to
-- both): Stolen Winter Veil Treats (two), Metzen the Reindeer (two)
EV.ELSEWHERE = { [79482] = true, [79483] = true, [79492] = true, [79495] = true }
-- New Year Celebrations!: the fireworks people have it on December 31 and January 1 only
EV.NEWYEAR = { [8860] = true, [8861] = true }
function EV.Locked(id, now)
  if EV.ELSEWHERE[id] then return true end
  local ny = EV.NEWYEAR[id]
  if not EV.GIFTS[id] and not ny then return false end
  now = now or EV.Now()
  if not (now and date) then return false end
  local ok, m, d = pcall(function() return tonumber(date("%m", now)), tonumber(date("%d", now)) end)
  if not ok or not m then return false end
  if ny then return not (m == 12 and d == 31 or m == 1 and d == 1) end
  return m == 12 and d < 25
end

-- ------------------------------------------------------------------ is it on now?
-- the game's holiday calendar (ForeverDB hol: dates packed the game's way; year 31 = every year)
-- (bits: minute 6, hour 5, weekday 3, day 6, month 4, year 5; day 63 / month 15 / year 31 = "any": a weekly
-- event like the Fishing Extravaganza has any day + any month and a weekday - it used to decode as day 64 /
-- month 16 and was never on)
local function unpackDate(d)
  local rawDay, rawMonth = math.floor(d / 16384) % 64, math.floor(d / 1048576) % 16
  return { min = d % 64, hour = math.floor(d / 64) % 32, wday = math.floor(d / 2048) % 8,
    day = rawDay ~= 63 and rawDay + 1 or nil, month = rawMonth ~= 15 and rawMonth + 1 or nil,
    year = math.floor(d / 16777216) % 32 }
end
-- the starts of an event date that could still be running now (most recent first is enough)
local function starts(t, now, thisYear)
  local out = {}
  if not t.day then
    -- weekly: the last time it was that weekday at that hour (WoW's weekday 0 = Sunday, os wday 1 = Sunday)
    local nt = date("*t", now)
    local back = (nt.wday - 1 - t.wday) % 7
    local ok, s = pcall(time, { year = nt.year, month = nt.month, day = nt.day - back, hour = t.hour, min = t.min })
    if ok and s then out[#out + 1] = s; out[#out + 1] = s - 7 * 86400 end
  elseif not t.month then
    -- monthly: that day of this month and of the month before
    local nt = date("*t", now)
    for _, m in ipairs({ nt.month, nt.month - 1 }) do
      local ok, s = pcall(time, { year = nt.year, month = m, day = t.day, hour = t.hour, min = t.min })
      if ok and s then out[#out + 1] = s end
    end
  else
    for _, y in ipairs(t.year == 31 and { thisYear - 1, thisYear } or { 2000 + t.year }) do
      local ok, s = pcall(time, { year = y, month = t.month, day = t.day, hour = t.hour, min = t.min })
      if ok and s then out[#out + 1] = s end
    end
  end
  return out
end
-- now on the realm's clock: holidays run by server time (the Fishing Extravaganza is Sunday 2-4 PM server
-- time - US Central on US realms), not your computer's. The game's calendar time is the realm's, turned into
-- the same kind of number time{} gives for the event dates.
function EV.Now()
  local CD = C_DateAndTime
  local ok, c = pcall(function() return CD and CD.GetCurrentCalendarTime and CD.GetCurrentCalendarTime() end)
  if ok and type(c) == "table" and c.year and c.month and (c.monthDay or c.day) and time then
    local ok2, t = pcall(time, { year = c.year, month = c.month, day = c.monthDay or c.day, hour = c.hour or 0, min = c.minute or 0 })
    if ok2 and t then return t end
  end
  return time and time()
end
function EV.Active(key, now)
  local e = EV.BY[key]
  local hol = D.db and D.db.hol
  if not (e and e.hol and hol and time) then return false end
  now = now or EV.Now()
  local thisYear = tonumber(date("%Y", now))
  for _, h in pairs(hol) do
    if type(h) == "table" and h[1] and e.hol[h[1]] then
      local hours = (h[7] and h[7][1]) or e.dur or 168
      for _, d in ipairs(h[8] or {}) do
        for _, start in ipairs(starts(unpackDate(d), now, thisYear)) do
          if now >= start and now < start + hours * 3600 then return true end
        end
      end
    end
  end
  return false
end

-- is an event's quest allowed in the normal route?
function EV.InRoute(key)
  if Q.char and Q.char.emode == key then return true end
  return Q.prefs and Q.prefs.seasonal and EV.Active(key) or false
end

-- ------------------------------------------------------------------ event mode
-- every quest of the event you could still do (race / class / not done) - the route takes the ones
-- you can pick up now, then their follow-ups
function EV.Targets(key)
  local set = {}
  local qx = D.db and D.db.qx
  if not qx then return set end
  for id in pairs(qx) do
    if EV.Of(id) == key and not QS.done[id] and not (EV.Locked(id) and not QS.log[id]) then
      local info = QS:Info(id)
      if info then set[id] = true end
    end
  end
  return set
end
-- quests per event you could still do (for the menu)
function EV.Counts()
  if EV.counts then return EV.counts end
  local out = {}
  local qx = D.db and D.db.qx
  for id in pairs(qx or {}) do
    local k = EV.Of(id)
    if k and not QS.done[id] and QS:Info(id) and not (EV.Locked(id) and not QS.log[id]) then out[k] = (out[k] or 0) + 1 end
  end
  EV.counts = out
  return out
end
Q:On("QC_QUESTS_CHANGED", function() EV.counts = nil end)

function EV.Mode(key)
  Q.char.emode = key
  if key and Q.char.dmode then Q.char.dmode = nil; Q.char.dwing = nil end
  if key then Q.char.xmode = nil; Q.char.gmode = nil; Q.char.farm = nil; Q.Arrow.PickedMode() end
  local P = Q.Planner
  if P and P.ModeChanged then P:ModeChanged() end
  Q:Send("QC_EMODE_CHANGED", key)
end
function EV.Name(key) local e = EV.BY[key]; return e and L[e.name] or key end

-- ------------------------------------------------------------------ the menu
local menu, noneText
function EV:Menu(anchor)
  local T = Q.T
  if not menu then
    menu = CreateFrame("Frame", "QuesticusEventMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    T.RFill(menu, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
    T.Border(menu, T.c.line, 6)
    menu.title = T.Text(menu, 12, T.c.gold)
    menu.title:SetPoint("TOPLEFT", 10, -8)
    menu.title:SetText(L["Event mode"])
    menu.sub = T.Text(menu, 10, T.c.dim)
    menu.sub:SetPoint("TOPLEFT", menu.title, "BOTTOMLEFT", 0, -3)
    menu.sub:SetPoint("RIGHT", -10, 0)
    menu.sub:SetText(L["Event quests stay out of your route. Pick an event to route every quest of it you can do."])
    menu.rows = {}
    local away = 0
    menu:SetScript("OnUpdate", function(self, el)
      if self:IsMouseOver() or (EV.menuAnchor and EV.menuAnchor:IsMouseOver()) then away = 0 return end
      away = away + el
      if away > 1.5 then self:Hide() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusEventMenu") end
    Q.T.OneMenu(_G["QuesticusEventMenu"])
  end
  local counts = EV.Counts()
  local items = {}
  if Q.char.emode then
    items[#items + 1] = { text = L["Leave event mode"], icon = "Interface\\Icons\\Spell_ChargeNegative",
      tip = L["Back to your normal route"], fn = function() EV.Mode(nil) end }
  end
  for _, e in ipairs(EV.LIST) do
    local n = counts[e.key] or 0
    if n > 0 then
      local on = EV.Active(e.key)
      local cur = Q.char.emode == e.key
      -- only an event that's on now can be picked ("Other events" have no dates: always; the one you're in: to leave it)
      local can = on or e.key == "other" or cur
      local label = L[e.name] .. "  |cff9d9d9d(" .. n .. ")|r" .. (on and ("  |cff7fdc5a" .. L["on now"] .. "|r") or "")
      if not can then label = "|cff7f7f7f" .. L[e.name] .. "  (" .. n .. ")|r" end
      if cur then label = "|cffffd100> |r" .. label end
      items[#items + 1] = { text = label, icon = e.icon, key = e.key, off = not can,
        tip = cur and L["Event mode is on for this event - click to leave it"]
          or (not can and L["Not on right now - you can pick it while the event is on."])
          or L("Route every %s quest you can do (%d)", L[e.name], n),
        fn = can and function() EV.Mode(not cur and e.key or nil) end or nil }
    end
  end
  items[#items + 1] = { text = (Q.prefs.seasonal and "|cff7fdc5a[x]|r " or "|cff9d9d9d[ ]|r ") .. L["Events that are on now in my normal route"],
    tip = L["Quests of an event that is on right now join your normal route (off: only in event mode)"],
    fn = function() Q.prefs.seasonal = not Q.prefs.seasonal; EV.Reset(); Q:Send("QC_PREFS_CHANGED") end }
  local y = -40
  for i, it in ipairs(items) do
    local r = menu.rows[i]
    if not r then
      r = CreateFrame("Button", nil, menu)
      r:SetHeight(22)
      r.hl = T.Glow(r, 0.08)
      r.icon = r:CreateTexture(nil, "ARTWORK")
      r.icon:SetSize(18, 18)
      r.icon:SetPoint("LEFT", 4, 0)
      r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      T.RoundIcon(r.icon)
      r.text = T.Text(r, 11, T.c.text)
      r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
      r.text:SetPoint("RIGHT", -4, 0)
      r.text:SetJustifyH("LEFT")
      r.text:SetWordWrap(false)
      r:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      menu.rows[i] = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 6, y)
    r:SetPoint("RIGHT", menu, "RIGHT", -6, 0)
    r.icon:SetTexture(it.icon)
    r.icon:SetShown(it.icon ~= nil)
    r.icon:SetDesaturated(it.off == true)
    r.icon:SetAlpha(it.off and 0.5 or 1)
    r.text:SetText(it.text)
    r.tip = it.tip
    r.hl:SetShown(not it.off)
    r:SetScript("OnClick", function() if not it.fn then return end menu:Hide(); it.fn() end)
    r:Show()
    y = y - 23
  end
  for i = #items + 1, #menu.rows do menu.rows[i]:Hide() end
  if #items == 1 then
    noneText = noneText or T.Text(menu, 11, T.c.dim)
    noneText:SetPoint("TOPLEFT", 10, y - 2)
    noneText:SetText(L["No event quests left for you."])
    noneText:Show()
    y = y - 20
  elseif noneText then
    noneText:Hide()
  end
  menu:SetSize(300, -y + 8)
  menu:ClearAllPoints()
  menu:SetPoint("TOPRIGHT", anchor or UIParent, "BOTTOMRIGHT", 0, -2)
  EV.menuAnchor = anchor
  menu:Show()
  return items
end

Q:Command("events", "event mode: route every quest of a holiday / world event (/qc events off)", function(arg)
  arg = arg and arg:lower() or ""
  if arg == "off" then EV.Mode(nil); Q:Print(L["event mode off"]); return end
  for _, e in ipairs(EV.LIST) do
    if arg ~= "" and (e.key == arg or e.name:lower():find(arg, 1, true)) then
      if e.key ~= "other" and not EV.Active(e.key) then Q:Print(L["Not on right now - you can pick it while the event is on."]); return end
      EV.Mode(e.key); Q:Print(L("event mode: %s", L[e.name])); return
    end
  end
  local G = Q.Guide
  EV:Menu(G and G.evButton or nil)
end)
