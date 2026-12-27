-- Questicus collection mode: Questicus stops guiding (no guide window, arrow, route lines, map
-- waypoint or auto accept / hand in) and only records, for the database and for later routes:
--   * everything the recorder always keeps (objective spots, loot sources, quest givers / takers)
--   * the paths you walk (Paths.lua) and how long objectives take you (Learn.lua)
--   * every quest's reward as you hand it in: XP, money, your level (QuesticusCollect.qrw)
--   * the order you did things in, with where and when (QuesticusCollect.route[character])
-- Recording also runs outside collection mode; this mode is for playing your own way (or with
-- another guide) while Questicus watches. Per character: /qc collectonly or the Options window.
local Q = Questicus
local L = Q.L
local CM = {}
Q.CollectMode = CM

local ROUTE_MAX = 4000

function Q.CollectOnly() return Q.char ~= nil and Q.char.collectOnly == true end

local function db()
  QuesticusCollect = QuesticusCollect or {}
  local c = QuesticusCollect
  c.qrw = c.qrw or {}
  c.route = c.route or {}
  return c
end
CM.db = db

local function charKey()
  local n = Q.UnitName and Q.UnitName("player") or (UnitName and UnitName("player")) or "?"
  local realm = GetRealmName and GetRealmName() or ""
  -- (a number made of it, not the name: this file can be handed on)
  return "#" .. Q.Author.Hash((tostring(n) .. "-" .. tostring(realm)):lower())
end
-- the route log: names from before that are numbers now, and only the author's own is kept long (nothing in the game reads it)
Q:On("PLAYER_LOGIN", function()
  Q.After(4, function()
    local r = QuesticusCollect and QuesticusCollect.route
    if type(r) ~= "table" then return end
    local old = {}
    for k in pairs(r) do if type(k) == "string" and k:sub(1, 1) ~= "#" then old[#old + 1] = k end end
    for _, k in ipairs(old) do
      local n = "#" .. Q.Author.Hash(k:lower())
      -- (what was logged since the login comes after the old ones)
      if type(r[n]) == "table" and type(r[k]) == "table" then for _, e in ipairs(r[n]) do r[k][#r[k] + 1] = e end end
      r[n], r[k] = r[k], nil
    end
    if Q.Author:IsAuthor() then return end
    ROUTE_MAX = 500
    for k, l in pairs(r) do
      if type(l) == "table" and #l > ROUTE_MAX then
        local keep = {}
        for i = #l - ROUTE_MAX + 1, #l do keep[#keep + 1] = l[i] end
        r[k] = keep
      end
    end
  end)
end)

local function where()
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if not pos then return map end
  local x, y = pos.x, pos.y
  if pos.GetXY then x, y = pos:GetXY() end
  if not x then return map end
  return map, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5)
end

-- one entry of the route log: { what, quest, map, x, y, time (seconds played this session), level }
function CM:Log(what, id)
  if not (Q.db and Q.db.collect ~= false) then return end
  local r = db().route
  local k = charKey()
  local list = r[k]
  if not list then list = {}; r[k] = list end
  local map, x, y = where()
  list[#list + 1] = { what, id or 0, map or 0, x or 0, y or 0, math.floor(GetTime and GetTime() or 0), Q.player and Q.player.level or 0 }
  if #list > ROUTE_MAX then table.remove(list, 1) end
  return list[#list]
end

-- what a quest really gave (the game passes XP and money with QUEST_TURNED_IN)
function CM:Reward(id, xp, money)
  if not (id and Q.db and Q.db.collect ~= false) then return end
  local lv = Q.player and Q.player.level or 0
  local t = db().qrw
  local e = t[id]
  if not e then e = {}; t[id] = e end
  e[lv] = { tonumber(xp) or 0, tonumber(money) or 0 }
  return e[lv]
end

local function safe(v) if Q.Secret and Q.Secret(v) then return nil end return v end
Q:On("QUEST_ACCEPTED", function(a, b)
  local id = safe(b) or safe(a)     -- (index, questID) on old clients, (questID) on new ones
  if type(id) == "number" then CM:Log("a", id) end
end)
Q:On("QUEST_TURNED_IN", function(id, xp, money)
  id, xp, money = safe(id), safe(xp), safe(money)
  if type(id) ~= "number" then return end
  CM:Log("t", id)
  CM:Reward(id, xp, money)
end)
Q:On("TAXIMAP_CLOSED", function() if UnitOnTaxi and UnitOnTaxi("player") then CM:Log("f", 0) end end)
Q:On("PLAYER_LEVEL_UP", function(lv) CM:Log("l", tonumber(safe(lv)) or 0) end)

local function hideGuiding()
  local g = Q.Guide and Q.Guide.Frame and Q.Guide.Frame()
  if g then g:Hide() end
  if Q.Tuck then Q.Tuck.Paint() end               -- (tucked away: that goes too)
  if Q.Arrow and Q.Arrow.Update then pcall(Q.Arrow.Update, Q.Arrow) end
  if Q.Pins then
    if Q.Pins.RefreshWorld then Q.Pins:RefreshWorld(true) end
    if Q.Pins.RefreshMinimap then Q.Pins:RefreshMinimap() end
  end
end

function CM:Set(on)
  -- (its settings into its profile; back again: what the others changed in it meanwhile)
  if on and Q.Profiles then pcall(Q.Profiles.Save) end
  Q.char.collectOnly = on and true or nil
  if not on and Q.Profiles then pcall(Q.Profiles.Back) end
  if on then
    hideGuiding()
    Q:Print(L["collection mode on: Questicus records routes, quests, XP and rewards and doesn't guide"])
  else
    Q:Print(L["collection mode off: guiding again"])
    if Q.Planner then Q.Planner:BuildAsync() end
    Q:ShowGuide()
  end
  CM.ApplyAll()
end

-- Collection mode turns every Questicus feature off (it only records), and back on with it off:
-- map and minimap icons, nameplate marks and tooltip lines, the quest tracker (the game's own comes
-- back), pop-ups, the quest item button, the boss tracker, the guide and arrow, automatic accepting / handing
-- in / flying, the map pin.
function CM.ApplyAll()
  local function try(f, ...) if f then pcall(f, ...) end end
  if Q.Pins then try(Q.Pins.RefreshWorld, Q.Pins, true); try(Q.Pins.RefreshMinimap, Q.Pins) end
  if Q.Marks then try(Q.Marks.RefreshPlates, Q.Marks) end
  if Q.Tracker then try(Q.Tracker.ApplyBlizzard, Q.Tracker); try(Q.Tracker.Refresh, Q.Tracker) end
  if Q.QuestItem then try(Q.QuestItem.Refresh, Q.QuestItem) end
end

-- how much has been collected
function CM:Counts()
  local c = db()
  local n = { rewards = 0, route = 0, spots = 0, sources = 0, npcs = 0 }
  for _ in pairs(c.qrw) do n.rewards = n.rewards + 1 end
  for _, l in pairs(c.route) do n.route = n.route + #l end
  for _ in pairs(c.qsp or {}) do n.spots = n.spots + 1 end
  for _ in pairs(c.qsrc or {}) do n.sources = n.sources + 1 end
  for _ in pairs(c.sp or {}) do n.npcs = n.npcs + 1 end
  return n
end

Q:On("QC_READY", function() if Q.CollectOnly() then hideGuiding(); Q.After(1, CM.ApplyAll) end end)

Q:Command("collectonly", "collection mode: only record (routes, quests, XP, rewards), no guiding - on / off", function()
  CM:Set(not Q.CollectOnly())
  local n = CM:Counts()
  Q:Print((L["collected so far: %d quest rewards, %d route entries, %d quests with objective spots, %d loot sources, %d NPC spots"])
    :format(n.rewards, n.route, n.spots, n.sources, n.npcs))
end)
