-- Questicus + Command Center: when Command Center is installed, Questicus uses its theme colours
-- and shows up as one of its tools (home tile, Tools window, dock, Button Box). Without Command
-- Center, Questicus runs on its own (its own minimap button, the same look).
-- Inside Command Center it wears the theme: a white glyph (Media\i_questicus) tinted gold like every
-- Command Center tool. On its own it keeps its personal icon (Media\icon).
local Q = Questicus
local L = Q.L
local T = Q.T

local registered = false
local function register()
  local CC = _G.CommandCenter
  if registered or not (CC and CC.RegisterTool) then return end
  registered = CC:RegisterTool({
    label = "Questicus",
    desc = L["Step-by-step questing: route, arrow, map pins and gear upgrades"],
    icon = Q.MEDIA .. "i_questicus",
    tint = true,
    window = "QuesticusGuide",
    available = function() return true end,
    isOn = function() local f = Q.Guide.Frame(); return f and f:IsShown() or false end,
    set = function(on)
      if on then Q:ShowGuide() else Q:HideGuide() end    -- (the setting says what you chose, wherever you chose it)
    end,
  }) and true or false
end

T.ApplyCommandCenter()        -- colours before any Questicus window is built
register()
Q:On("PLAYER_LOGIN", function() T.ApplyCommandCenter(); register() end)

-- ------------------------------------------------------------------ Questicus Maps
-- Questicus Maps (the built-in world map, from OpenMap - WorldMap\): Questicus draws on its stitched
-- world map (route, steps, objectives, quest
-- givers placed by world position, so they show across the whole stitched view and above its art),
-- adds its switches to the map's menu and its quests to its dungeon cards. (With the standalone
-- OpenMap addon still on, the same is done through its OpenMapAPI.)
local omHooked = false
local function openMap()
  local OM = _G.QuesticusMapAPI or _G.OpenMapAPI
  local ev = (OM == _G.QuesticusMapAPI) and "QuesticusMap_" or "OpenMap_"
  if omHooked or type(OM) ~= "table" or not OM.CanvasFromWorldPos then return end
  omHooked = true
  local PN, QS = Q.Pins, Q.Quests
  PN.openMap = true
  local owner = "Questicus"
  local function redraw() Q.Throttle("openmap", 0.15, function() PN:RefreshWorld() end) end
  if OM.RegisterCallback then
    pcall(OM.RegisterCallback, owner, ev .. "ViewChanged", redraw)
    pcall(OM.RegisterCallback, owner, ev .. "StitchedChanged", redraw)
  end
  if OM.RegisterMenuToggle then
    local icon = Q.MEDIA .. "icon"
    local function toggle(id, label, get, set)
      pcall(OM.RegisterMenuToggle, owner, { id = id, label = label, icon = icon, section = "Questicus", get = get, set = function(v) set(v); PN:RefreshWorld() end })
    end
    toggle("bar", L["Questicus bar"], function() return Q.MapBar.On() end, function(v) Q.MapBar.Set(v) end)
    toggle("route", L["Route and steps"], function() return Q.db.pins.world ~= false end, function(v) Q.db.pins.world = v end)
    toggle("objectives", L["Quest objectives"], function() return Q.db.pins.objectives ~= false end, function(v) Q.db.pins.objectives = v end)
    toggle("givers", L["Quests you can pick up"], function() return Q.db.pins.others == true end, function(v) Q.db.pins.others = v end)
    toggle("areas", L["Objective areas"], function() return Q.db.pins.areas ~= false end, function(v) Q.db.pins.areas = v end)
    toggle("rares", L["Rares and notable drops"], function() return Q.prefs.collectibles == true end, function(v) Q.prefs.collectibles = v end)
  end
  if OM.RegisterDungeonSection and Q.Dungeons then
    pcall(OM.RegisterDungeonSection, owner, function(info)
      local lines = {}
      local lv = Q.player.level or 1
      local shown = {}
      for _, inst in ipairs((info and info.instances) or {}) do
        for _, e in ipairs(Q.Dungeons:List()) do
          -- (a wing's card: "Scarlet Monastery - Library" = that wing's entry)
          if (e.title and e.title == inst.name) or (not e.title and e.name == inst.name) then
            for _, id in ipairs(e.quests) do
              local qi = not shown[id] and QS:Info(id)
              shown[id] = true
              if qi and #lines < 38 then
                local st = Q.Dungeons:QuestStatus(id, lv)
                lines[#lines + 1] = ("[%d] %s  |cff9d9d9d%s|r"):format(qi.level, qi.title, st)
              end
            end
          end
        end
      end
      if #lines == 0 then return nil end
      lines[#lines + 1] = "|cff9d9d9d" .. L["/qc dungeons - Get all quests routes you to them"] .. "|r"
      return L["Questicus quests"], lines
    end)
  end
  PN:RefreshWorld()
end
Q.OpenMapHook = openMap
Q:On("QC_READY", openMap)
Q:On("ADDON_LOADED", function(name) if name == "OpenMap" then Q.After(0.5, openMap) end end)

-- The quest log's search box on the world map: with Questicus Maps' resizable map window the game
-- could make it much wider than the quest log, so it ran off across the screen and pushed the buttons
-- that sit to its right (anchored to its right edge) out of sight. Its width is set so the box and
-- those buttons end at the quest list's right edge. Corrected inside the game's own SetWidth / SetPoint
-- calls (same frame: no flashing), out of combat only (it is Blizzard's frame).
local function searchBox()
  local qm = _G.QuestMapFrame
  local scroll = _G.QuestScrollFrame
  local box = (scroll and scroll.SearchBox) or (qm and qm.QuestsFrame and qm.QuestsFrame.SearchBox) or (qm and qm.SearchBox)
  return box, scroll
end
-- how far the frames chained to the box's right edge (buttons) reach past it; and where the first
-- other button on its row starts (the box must stop before it, not run under it)
local function rightExtent(box)
  local parent = box:GetParent()
  if not (parent and parent.GetChildren) then return 0 end
  local kids = { parent:GetChildren() }
  local chained, more = { [box] = true }, true
  local br = box:GetRight() or 0
  local reach = 0
  while more do
    more = false
    for _, c in ipairs(kids) do
      if not chained[c] and c.GetNumPoints then
        for i = 1, c:GetNumPoints() do
          local _, rel = c:GetPoint(i)
          if rel and chained[rel] then
            chained[c] = true; more = true
            if c:IsShown() and c:GetRight() then reach = math.max(reach, c:GetRight() - br) end
            break
          end
        end
      end
    end
  end
  local bl, bt, bb = box:GetLeft() or 0, box:GetTop() or 0, box:GetBottom() or 0
  local stop
  for _, c in ipairs(kids) do
    if not chained[c] and c.IsShown and c:IsShown() and c.GetLeft then
      local cl, ct, cb = c:GetLeft(), c:GetTop(), c:GetBottom()
      if cl and ct and cb and cl > bl + 40 and ct > bb and cb < bt and (c:GetWidth() or 0) < 80 then
        stop = math.min(stop or cl, cl)
      end
    end
  end
  return math.max(0, reach), stop
end
-- the map window's own corner buttons (close, full screen): over the quest log, which the game
-- puts in a higher strata - with the log at the window's top they were hidden under its search bar
local function cornerButtons()
  local m = WorldMapFrame
  if not m then return {} end
  local bf = type(m.BorderFrame) == "table" and m.BorderFrame or nil
  local out = {}
  for _, b in ipairs({ bf and bf.CloseButton or false, bf and bf.MaximizeMinimizeFrame or false, m.CloseButton or false,
    m.MaximizeMinimizeFrame or false, bf and bf.Tutorial or false }) do
    if type(b) == "table" and b.IsShown and b:IsShown() then out[#out + 1] = b end
  end
  return out
end
-- The map window's close / full-screen buttons hang off its border frame's top-right corner. With
-- Questicus Maps sizing the window, the game kept that border wider than the window (it adds the quest
-- log's width again), so the buttons - and the quest log's filter button chained to them - sat past
-- the window's right edge, out of sight. They're put back in the window's own top-right corner.
local movingCorner = false
local function placeCornerButtons()
  local m = WorldMapFrame
  local bf = m and type(m.BorderFrame) == "table" and m.BorderFrame or nil
  local close = bf and type(bf.CloseButton) == "table" and bf.CloseButton or nil
  if not (close and close.GetRight and m:GetRight()) or movingCorner then return end
  local mr, cr = m:GetRight(), close:GetRight()
  if not cr or cr <= mr + 2 then return end
  movingCorner = true
  local p, rel, rp, x, y = close:GetPoint(1)
  close:ClearAllPoints()
  -- (same spot in the corner as the game gives it, against the window instead of the wider border)
  if rel == bf or rel == nil then
    close:SetPoint(p or "TOPRIGHT", m, rp or p or "TOPRIGHT", x or 0, y or 0)
  else
    close:SetPoint("TOPRIGHT", m, "TOPRIGHT", 0, 0)
  end
  -- the full-screen button normally hangs off the close button; if not, it goes next to it
  local mm = type(bf.MaximizeMinimizeFrame) == "table" and bf.MaximizeMinimizeFrame or nil
  if mm and mm.GetRight and mm:GetRight() and mm:GetRight() > mr + 2 then
    mm:ClearAllPoints()
    mm:SetPoint("RIGHT", close, "LEFT", 8, 0)
  end
  movingCorner = false
end

function Q.RaiseMapCorner()
  if InCombatLockdown and InCombatLockdown() then return end
  pcall(placeCornerButtons)
  local qm = _G.QuestMapFrame
  local top = qm and qm:IsVisible() and math.min(9990, (qm:GetFrameLevel() or 0) + 700)
  for _, b in ipairs(cornerButtons()) do
    if top then
      if b:GetFrameStrata() ~= qm:GetFrameStrata() then pcall(b.SetFrameStrata, b, qm:GetFrameStrata()) end
      if (b:GetFrameLevel() or 0) < top then pcall(b.SetFrameLevel, b, top) end
    end
  end
  if Q.FitQuestSearch then Q.FitQuestSearch() end
end

local fixing = false
function Q.FitQuestSearch()
  if fixing or (InCombatLockdown and InCombatLockdown()) then return end
  local box, scroll = searchBox()
  if not (box and scroll and box.GetRight and box:IsVisible()) then return end
  local l, r = box:GetLeft(), box:GetRight()
  local edge = (scroll.ScrollBar and scroll.ScrollBar:IsShown() and scroll.ScrollBar:GetRight()) or scroll:GetRight()
  if not (l and r and edge) then return end
  local reach, stop = rightExtent(box)
  -- (and before the window's close / full screen buttons, when the bar is on their row)
  local bt, bb = box:GetTop(), box:GetBottom()
  for _, b in ipairs(cornerButtons()) do
    local cl, ct, cb = b:GetLeft(), b:GetTop(), b:GetBottom()
    if cl and ct and cb and bt and bb and ct > bb and cb < bt and cl > l + 40 then stop = math.min(stop or cl, cl) end
  end
  local limit = math.min(edge, stop and (stop - 3) or edge)
  -- the game gives it its right width while there's text in it (seen in game): kept, and used when empty
  local typed = box.GetText and box:GetText() or ""
  if typed ~= "" then
    local w = box:GetWidth()
    if w and w >= 80 and r <= limit + 2 then Q.db.questSearchW = math.floor(w + 0.5) end
    return
  end
  local good = Q.db.questSearchW
  if good and good >= 80 and l + good + reach <= limit + 2 then limit = l + good + reach + 2 end
  local want = math.floor(limit - l - reach - 2)
  if want < 80 then return end
  -- only when it runs past the quest list or under a button (the game's own width otherwise stands)
  if r + reach <= limit + 2 then return end
  fixing = true
  if box:GetNumPoints() > 1 then
    local p, rel, rp, x, y = box:GetPoint(1)
    box:ClearAllPoints()
    box:SetPoint(p or "TOPLEFT", rel or scroll, rp or p or "TOPLEFT", x or 0, y or 0)
  end
  box:SetWidth(want)
  fixing = false
end
local function hookSearch()
  local box = searchBox()
  local qm = _G.QuestMapFrame
  if not box or Q.searchHooked then return end
  Q.searchHooked = true
  -- right after the game sizes or anchors it (same frame), and once laid out
  hooksecurefunc(box, "SetWidth", Q.FitQuestSearch)
  hooksecurefunc(box, "SetSize", Q.FitQuestSearch)
  hooksecurefunc(box, "SetPoint", Q.FitQuestSearch)
  box:HookScript("OnShow", Q.FitQuestSearch)
  box:HookScript("OnTextChanged", function() Q.After(0, Q.FitQuestSearch) end)
  box:HookScript("OnEditFocusLost", function() Q.After(0, Q.FitQuestSearch) end)
  box:HookScript("OnSizeChanged", Q.FitQuestSearch)
  if qm then
    qm:HookScript("OnShow", Q.FitQuestSearch); qm:HookScript("OnSizeChanged", Q.FitQuestSearch)
    qm:HookScript("OnShow", function() Q.RaiseMapCorner(); Q.After(0, Q.RaiseMapCorner) end)
  end
  if WorldMapFrame then
    WorldMapFrame:HookScript("OnShow", function() Q.After(0, Q.RaiseMapCorner) end)
    WorldMapFrame:HookScript("OnSizeChanged", function() Q.RaiseMapCorner() end)
    for _, fn in ipairs({ "SetDisplayState", "Maximize", "Minimize", "UpdateSpacerFrameAnchoring" }) do
      if type(WorldMapFrame[fn]) == "function" then
        hooksecurefunc(WorldMapFrame, fn, function() Q.RaiseMapCorner(); Q.After(0, Q.RaiseMapCorner) end)
      end
    end
    local bf = type(WorldMapFrame.BorderFrame) == "table" and WorldMapFrame.BorderFrame or nil
    local close = bf and type(bf.CloseButton) == "table" and bf.CloseButton or nil
    if close and close.SetPoint then hooksecurefunc(close, "SetPoint", function() if not movingCorner then Q.After(0, Q.RaiseMapCorner) end end) end
  end
  if qm then qm:HookScript("OnHide", function() Q.After(0, Q.RaiseMapCorner) end) end
  if WorldMapFrame then WorldMapFrame:HookScript("OnSizeChanged", Q.FitQuestSearch) end
  Q.FitQuestSearch()
end
Q:On("PLAYER_LOGIN", function() Q.After(2, hookSearch) end)
Q:On("PLAYER_REGEN_ENABLED", function() Q.After(0.2, Q.FitQuestSearch) end)
-- (the layout dump below is manual only: run by itself it walked and measured every frame on screen -
-- nameplates included, which taints - each session the first time the search box showed)

-- /qc questlogdebug: the search box's row (its anchors, its neighbours' places) saved for a bug report
Q:Command("questlogdebug", "save the world map quest log's search bar layout (for a bug report)", function(arg)
  local quiet, tag = tostring(arg or ""):match("^(quiet)%s*(%S*)")
  local box = searchBox()
  if not box then Q:Print(L["no quest log search box found"]); return end
  local function name(f) return f and (f.GetDebugName and f:GetDebugName() or f.GetName and f:GetName()) or tostring(f) end
  local function desc(f)
    local pts = {}
    for i = 1, (f.GetNumPoints and f:GetNumPoints() or 0) do
      local p, rel, rp, x, y = f:GetPoint(i)
      pts[#pts + 1] = ("%s>%s:%s(%.0f,%.0f)"):format(tostring(p), name(rel), tostring(rp), x or 0, y or 0)
    end
    return ("%s shown=%s L=%.0f R=%.0f T=%.0f B=%.0f W=%.0f lvl=%s pts=%s"):format(name(f), tostring(f:IsShown()),
      f:GetLeft() or -1, f:GetRight() or -1, f:GetTop() or -1, f:GetBottom() or -1, f:GetWidth() or -1,
      tostring(f:GetFrameLevel()), table.concat(pts, " "))
  end
  local out = { "box: " .. desc(box), "parent: " .. desc(box:GetParent()) }
  local sc = _G.QuestScrollFrame
  if sc then out[#out + 1] = "scroll: " .. desc(sc) end
  if _G.QuestMapFrame then out[#out + 1] = "questmap: " .. desc(_G.QuestMapFrame) end
  for _, c in ipairs({ box:GetParent():GetChildren() }) do if c ~= box then out[#out + 1] = "kid: " .. desc(c) end end
  local qm = _G.QuestMapFrame
  if qm then for _, c in ipairs({ qm:GetChildren() }) do out[#out + 1] = "qmkid: " .. desc(c) end end
  local qf = qm and qm.QuestsFrame
  if qf and qf ~= box:GetParent() then for _, c in ipairs({ qf:GetChildren() }) do out[#out + 1] = "qfkid: " .. desc(c) end end
  -- every visible frame over the window's top-right corner and over the step icon (what covers what)
  local function at(px, py)
    local list, f, n = {}, EnumerateFrames and EnumerateFrames(), 0
    while f and n < 60000 do
      n = n + 1
      if not (f.IsForbidden and f:IsForbidden()) and f.IsVisible and f:IsVisible() and f.GetLeft then
        local k = f:GetEffectiveScale() or 1
        local L, R, T, B = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
        if Q.Secret(k) or Q.Secret(L) or Q.Secret(R) or Q.Secret(T) or Q.Secret(B) then L = nil end
        if L and R and T and B and L * k <= px and R * k >= px and B * k <= py and T * k >= py then
          list[#list + 1] = ("%s strata=%s lvl=%s"):format(name(f), tostring(f:GetFrameStrata()), tostring(f:GetFrameLevel()))
        end
      end
      f = EnumerateFrames(f)
    end
    return list
  end
  local m = WorldMapFrame
  if m and m:GetRight() then
    local k = m:GetEffectiveScale()
    for _, l in ipairs(at((m:GetRight() - 12) * k, (m:GetTop() - 12) * k)) do out[#out + 1] = "corner: " .. l end
  end
  for _, b in ipairs(cornerButtons()) do out[#out + 1] = "cornerbtn: " .. desc(b) end
  local ic = Q.Pins.leg and Q.Pins.leg.icon
  if ic and ic:IsVisible() then
    local x, y = ic:GetCenter()
    local k = ic:GetEffectiveScale()
    for _, l in ipairs(at(x * k, y * k)) do out[#out + 1] = "stepicon: " .. l end
  end
  Q.db.uiDebug = Q.db.uiDebug or {}
  Q.db.uiDebug[(tag and tag ~= "") and tag or "manual"] = out
  if not quiet then Q:Print(L["saved - /reload (or log out) so it's written to disk"]) end
end)

-- ------------------------------------------------------------------ open-the-map trace
-- What happens in the first 3 seconds after the map opens (map changes, Questicus redraws and why,
-- waypoint / super-tracking changes, the quest log list being rebuilt and who asked for it), kept for
-- the last 3 openings in QuesticusDB.uiDebug.opens - for finding what redraws things on opening.
local trace, traceStart
function Q.Trace(what)
  if not (trace and traceStart and GetTime) then return end
  local t = GetTime() - traceStart
  if t > 3 then trace = nil return end
  if #trace < 120 then trace[#trace + 1] = ("%.2f %s"):format(t, what) end
end
local function caller()
  local st = debugstack and debugstack(3, 3, 0) or ""
  st = st:gsub("Interface[\\/]AddOns[\\/]", ""):gsub("\n", " < ")
  return st:sub(1, 220)
end
-- (only while debugging - /qc debug on: hooks on the map, its canvas and the quest log functions, and a
-- SavedVariables write on every map opening, aren't for everyone)
Q:On("PLAYER_LOGIN", function()
  if not WorldMapFrame or not (Q.db and Q.db.debug) then return end
  WorldMapFrame:HookScript("OnShow", function()
    trace, traceStart = { ("open on map %s"):format(tostring(WorldMapFrame:GetMapID())) }, GetTime and GetTime() or 0
    Q.db.uiDebug = type(Q.db.uiDebug) == "table" and Q.db.uiDebug or {}
    local opens = Q.db.uiDebug.opens or {}
    table.insert(opens, 1, trace)
    while #opens > 3 do table.remove(opens) end
    Q.db.uiDebug.opens = opens
  end)
  if WorldMapFrame.OnMapChanged then
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function(m) Q.Trace("map -> " .. tostring(m:GetMapID())) end)
  end
  for _, fn in ipairs({ "QuestLogQuests_Update", "QuestMapFrame_UpdateAll", "QuestMapFrame_ResetFilters" }) do
    if type(_G[fn]) == "function" then hooksecurefunc(fn, function() Q.Trace(fn .. " from " .. caller()) end) end
  end
  local sc = WorldMapFrame.ScrollContainer
  if sc and sc.Child then
    sc.Child:HookScript("OnSizeChanged", function(_, w, h) Q.Trace(("canvas %dx%d"):format(w or 0, h or 0)) end)
    -- (who sizes it, the first few times after opening)
    local told = 0
    for _, fn in ipairs({ "SetSize", "SetWidth", "SetHeight", "SetScale" }) do
      hooksecurefunc(sc.Child, fn, function(_, a1, a2)
        if trace and told < 6 then told = told + 1; Q.Trace(("canvas:%s(%s,%s) from %s"):format(fn, tostring(a1), tostring(a2), caller())) end
      end)
    end
    WorldMapFrame:HookScript("OnShow", function() told = 0 end)
  end
end)
for _, ev in ipairs({ "SUPER_TRACKING_CHANGED", "USER_WAYPOINT_UPDATED", "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED" }) do
  Q:On(ev, function() Q.Trace(ev) end)
end

-- ------------------------------------------------------------------ MapUtils zooms the map as well
-- Bug job T-0024 ("map glitches": jumping to other zooms, icons the wrong size). MapUtils' "One Map" (on unless
-- turned off) keeps a zoom of its own and puts it back every frame, and sizes every icon for it ten times a second;
-- Questicus Maps does the same with its own. Only one of them can: the player says which, once, as the map opens.
-- Nothing of MapUtils is changed without that click. (Its window sizing can hold the zoom too, with One Map off:
-- seen only by the map's scale staying another one than Questicus Maps set, so that's looked for as well.)
local MU = {}
Q.MapClash = MU
local function muLoaded()
  local f = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  return f and f("MapUtils") and true or false
end
local function ourMap() return type(QuesticusMapDB) == "table" and type(QuesticusMapDB.worldmap) == "table" and QuesticusMapDB.worldmap or nil end
function MU.OneMap()
  local db = _G.MAUTTAB
  return type(db) == "table" and db.ONEMAP ~= false and db.MOD_MAPWINDOW ~= false
end
-- both would zoom: MapUtils is on and Questicus' own seamless map too (not with the standalone OpenMap)
function MU.Both()
  local m = ourMap()
  return muLoaded() and not Q.mapStandalone and m ~= nil and m.enabled ~= false
end
-- ... and Questicus Maps is really the one drawing now (not in dungeons, not with the game's gamepad interface)
function MU.Drawing()
  local OM = _G.QuesticusMapAPI
  return OM and OM.IsStitched and OM.IsStitched() and true or false
end
-- the map's scale is another one than Questicus Maps set
function MU.Held()
  local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
  if not (MU.Drawing() and sc and sc.Child) or InCombatLockdown() then return false end
  local want, have = sc.currentScale, sc.Child:GetScale()
  if Q.Secret(want) or Q.Secret(have) or type(want) ~= "number" or type(have) ~= "number" or want <= 0 then return false end
  return math.abs(have - want) > want * 0.01
end
local function reload() local f = C_UI and C_UI.Reload or ReloadUI; if f then f() end end
local function fightFirst()
  if not InCombatLockdown() then return false end
  Q:Print(L["Not in combat."])
  return true
end
-- (what the button said when it was drawn, whatever was changed in MapUtils since: zoomOnly = its map zoom goes off,
-- else MapUtils itself. WORLDMAPZOOM is its other wheel zoom, which takes over when One Map is off)
function MU.Ours(zoomOnly)
  if fightFirst() then return end
  if zoomOnly then
    if type(_G.MAUTTAB) == "table" then _G.MAUTTAB.ONEMAP, _G.MAUTTAB.WORLDMAPZOOM = false, false end
  else
    local off = C_AddOns and C_AddOns.DisableAddOn or DisableAddOn
    if off then off("MapUtils") end
  end
  Q.db.mapClash = nil
  reload()
end
function MU.Theirs()
  if fightFirst() then return end
  local m = ourMap()
  if m then m.enabled = false end
  Q.db.mapClash = nil
  reload()
end
function MU.Leave()
  Q.db.mapClash = "both"
  if MU.card then MU.card:Hide() end
  Q:Print(L["Both stay on. /qc mapzoom asks again."])
end
function MU.Ask()
  local w = MU.card
  if not w then
    w = T.Window("QuesticusMapClash", 360, 230, "Two addons zoom your map", nil)
    MU.card = w
    w:SetFrameStrata("DIALOG")
    w:ClearAllPoints(); w:SetPoint("CENTER", 0, 80)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusMapClash") end
    w.text = T.Text(w, 12, T.c.text)
    w.text:SetPoint("TOPLEFT", 14, -34); w.text:SetWidth(332); w.text:SetJustifyH("LEFT")
    w.b = {}
    for i = 1, 3 do
      w.b[i] = T.Button(w, "", 332, 24)
      w.b[i]:SetPoint("BOTTOM", 0, 12 + (3 - i) * 28)
    end
  end
  local one = MU.OneMap()
  w.text:SetText((one and "" or L["One Map is off, but MapUtils still holds the map's zoom."] .. "\n\n") .. L["MapUtils and Questicus Maps both zoom the world map, and each puts its own zoom back. The map jumps and icons get the wrong size."] .. "\n\n" .. L["Which one should zoom it? Your interface reloads after the click."])
  w.b[1]:SetText(one and L["Questicus Maps (turns the zoom in MapUtils off)"] or L["Questicus Maps (turns MapUtils off)"])
  w.b[2]:SetText(L["MapUtils (turns Questicus Maps off)"])
  w.b[3]:SetText(L["Leave both on"])
  w.b[1]:SetScript("OnClick", function() MU.Ours(one) end)
  w.b[2]:SetScript("OnClick", MU.Theirs)
  w.b[3]:SetScript("OnClick", MU.Leave)
  local h = w.text:GetStringHeight()
  w:SetHeight(34 + (type(h) == "number" and not Q.Secret(h) and h or 90) + 14 + 3 * 28 + 12)
  w:Show()
end
local muAsked, muHeld = false, 0
local function muLook()
  if muAsked or Q.db.mapClash == "both" or not MU.Both() or not MU.Drawing() or InCombatLockdown() then return end
  if not (WorldMapFrame and WorldMapFrame:IsShown()) or (IsInInstance and IsInInstance()) then return end
  if not MU.OneMap() then
    -- (half a second of it: a zoom step of ours can be seen half done)
    muHeld = MU.Held() and muHeld + 1 or 0
    if muHeld < 3 then return end
  end
  muAsked = true
  MU.Ask()
end
Q:On("PLAYER_LOGIN", function()
  if not (WorldMapFrame and muLoaded()) then return end
  local f, at = CreateFrame("Frame", nil, WorldMapFrame), 0
  MU.ticker = f
  f:SetScript("OnUpdate", function(self, e)
    if muAsked then self:Hide() return end
    at = at + e
    if at < 0.25 then return end
    at = 0
    muLook()
  end)
end)
Q:Command("mapzoom", "choose which addon zooms the world map when MapUtils is on too", function()
  local m = ourMap()
  if MU.Both() and (MU.OneMap() or MU.Held()) then MU.Ask()
  elseif m and m.enabled == false then Q:Print(L["Questicus Maps is off. /qc map turns it on again."])
  else Q:Print(L["Only one addon zooms your world map: nothing to choose."]) end
end)

-- ------------------------------------------------------------------ map zoom trace (/qc maptrace)
-- For "the world map jumps to another zoom / the icons don't scale" (user 2026-12-13, with EllesmereUI,
-- MoveAny and other addons that touch the map): from the command on until the next /reload, every zoom,
-- pan, map change, data provider, map window move / scale and every change of the map's scale is written
-- down with the addon code that asked for it, in QuesticusDB.uiDebug.zoom (the last 300 lines; a call
-- repeated from the same place is one counted line, so a smooth zoom doesn't push the rest out). A jump of
-- the scale with no wheel turn just before it is kept on its own with the 20 lines before it
-- (uiDebug.zoomJumps, up to 10), and the window's own moves go to uiDebug.zoomWindow. Only hooks
-- (hooksecurefunc / HookScript): nothing of the map is changed by it.
local zt
local function zcaller()
  local st = debugstack and debugstack(4, 3, 0) or ""
  st = st:gsub("Interface[\\/]AddOns[\\/]", ""):gsub("%[string \"@?", ""):gsub("\"%]", ""):gsub("\n", " < ")
  return st:sub(1, 260)
end
local function zv(v)
  if Q.Secret(v) then return "?" end
  if type(v) == "number" then return ("%.3f"):format(v) end
  return tostring(v)
end
local function zstate()
  local m = WorldMapFrame
  local sc = m and m.ScrollContainer
  local function n(o, f)
    if not (o and o[f]) then return -1 end
    local ok, v = pcall(o[f], o)
    if ok and type(v) == "number" and not Q.Secret(v) then return v end
    return -1
  end
  return ("map %s canvas %.3f child %.3f win %.3f"):format(zv(m and m.GetMapID and m:GetMapID()),
    n(sc, "GetCanvasScale"), n(sc and sc.Child, "GetScale"), n(m, "GetScale"))
end
-- one line, or the line before counted again when it's the same call from the same place (with when the
-- last of them was and the map's state after it: a smooth zoom shows where it ended)
local function zadd(list, key, line, cap, t)
  local last = list[#list]
  if zt.lastKey[list] == key and type(last) == "string" then
    local n = (tonumber(last:match(" %(x(%d+), last ")) or 1) + 1
    list[#list] = last:gsub(" %(x%d+, last .-%)$", "") .. (" (x%d, last %.2f %s)"):format(n, t, zstate())
    return
  end
  zt.lastKey[list] = key
  list[#list + 1] = line
  if #list > cap then table.remove(list, 1) end
end
-- (withCaller: a call some code made - what "asked" for a change; the rest are only notes)
local function zlog(what, withCaller, list)
  if not zt then return end
  local t = GetTime and GetTime() or 0
  local from = withCaller and zcaller() or ""
  local key = what:gsub("%(.*", "") .. "|" .. from
  if withCaller then zt.asked, zt.askedBy = t, ("%.2f %s"):format(t, key) end
  zadd(list or zt.log, key, ("%.2f %s | %s%s"):format(t, what, zstate(),
    from ~= "" and (" | from " .. from) or ""), 300, t)
end
-- the saved trace as text (bug job T-0024: the trace is only in the player's own saved file, a ticket doesn't carry it):
-- the jumps with what came before them, then the last lines, short enough for a bug report
function Q.MapTraceText()
  local d = type(Q.db.uiDebug) == "table" and Q.db.uiDebug or {}
  local out = {}
  -- (a | starts a colour / icon code in a text box: "ZoomIn|HandyNotes" would swallow the addon's name)
  local function ln(l) out[#out + 1] = (tostring(l):gsub("|", "/")):sub(1, 220) end
  local log = type(d.zoom) == "table" and d.zoom or {}
  if #log == 0 then return nil end
  ln(log[1])
  for i, j in ipairs(type(d.zoomJumps) == "table" and d.zoomJumps or {}) do
    if i > 4 then break end
    ln("JUMP " .. tostring(j.at)); ln("  asked by: " .. tostring(j.askedBy))
    local b = type(j.before) == "table" and j.before or {}
    for k = math.max(1, #b - 4), #b do ln("  " .. tostring(b[k])) end
  end
  local w = type(d.zoomWindow) == "table" and d.zoomWindow or {}
  if #w > 0 then ln("WINDOW"); for k = math.max(1, #w - 4), #w do ln("  " .. tostring(w[k])) end end
  ln("LAST LINES")
  for k = math.max(2, #log - 14), #log do ln("  " .. tostring(log[k])) end
  return table.concat(out, "\n")
end
Q:Command("maptrace", "write down what zooms / moves the world map until the next /reload (for a bug report); /qc maptrace show = the saved one, to copy", function(arg)
  if arg == "show" then
    local text = Q.MapTraceText()
    if not text then Q:Print(L["No map trace saved yet - /qc maptrace starts one."]) return end
    Q.Way.ShowText(L["Map trace: Ctrl+C copies it - paste it into your bug report"], text)
    return
  end
  if zt then Q:Print(L["The map trace is already on - zoom the map until it goes wrong, then /reload."]) return end
  local m = WorldMapFrame
  local sc = m and m.ScrollContainer
  if not (m and sc) then return end
  Q.db.uiDebug = type(Q.db.uiDebug) == "table" and Q.db.uiDebug or {}
  zt = { log = { "trace started " .. date("%Y-%m-%d %H:%M:%S") }, jumps = {}, win = {}, lastKey = {}, asked = 0, wheel = 0 }
  Q.db.uiDebug.zoom, Q.db.uiDebug.zoomJumps, Q.db.uiDebug.zoomWindow = zt.log, zt.jumps, zt.win
  -- (the map's zoom and pan: Blizzard's scroll container; each one that exists on this client)
  for _, fn in ipairs({ "SetZoomTarget", "ZoomIn", "ZoomOut", "ResetZoom", "InstantPanAndZoom", "SetPanTarget",
      "SetNormalizedHorizontalScroll", "SetNormalizedVerticalScroll", "CreateZoomLevels", "SetCanvasSize" }) do
    if type(sc[fn]) == "function" then
      hooksecurefunc(sc, fn, function(_, a, b) zlog(("sc:%s(%s, %s)"):format(fn, zv(a), zv(b)), true) end)
    end
  end
  if sc.Child then
    for _, fn in ipairs({ "SetScale", "SetSize" }) do
      hooksecurefunc(sc.Child, fn, function(_, a, b) zlog(("canvas:%s(%s, %s)"):format(fn, zv(a), zv(b)), true) end)
    end
  end
  -- (the map: another map, its pins being sized / redrawn - "icons not scaling" - and who adds pin layers)
  for _, fn in ipairs({ "SetMapID", "NavigateToMap", "OnCanvasScaleChanged", "RefreshAllDataProviders", "AddDataProvider",
      "Maximize", "Minimize" }) do
    if type(m[fn]) == "function" then
      hooksecurefunc(m, fn, function(_, a) zlog(("map:%s(%s)"):format(fn, zv(type(a) == "table" and "provider" or a)), true) end)
    end
  end
  -- (the map window's place / scale: another addon scaling or moving the window - logged only when it changed)
  local function geo()
    local function n(f) local ok, v = pcall(f, m) if ok and type(v) == "number" and not Q.Secret(v) then return v end return 0 end
    return ("%.1f %.1f %.3f"):format(n(m.GetLeft), n(m.GetTop), n(m.GetScale))
  end
  local was = geo()
  for _, fn in ipairs({ "SetScale", "SetPoint", "ClearAllPoints" }) do
    if type(m[fn]) == "function" then
      hooksecurefunc(m, fn, function()
        local now = geo()
        if now == was then return end
        was = now
        zlog(("window %s now %s"):format(fn, now), true, zt.win)
      end)
    end
  end
  sc:HookScript("OnMouseWheel", function(_, delta)
    zt.wheel = GetTime and GetTime() or 0
    zlog(("wheel %s"):format(zv(delta)), false)
  end)
  -- (the scale read every frame while the map is open: a change nothing above asked for is written down; a big
  -- one with no wheel turn just before it is a jump - kept with the lines before it)
  local last
  local w = CreateFrame("Frame", nil, m)
  w:SetScript("OnUpdate", function()
    local k = sc.GetCanvasScale and sc:GetCanvasScale()
    if type(k) ~= "number" or Q.Secret(k) then return end
    if last and math.abs(k - last) > last * 0.005 then
      local t = GetTime and GetTime() or 0
      local unasked = t - (zt.asked or 0) > 0.3
      if unasked then zlog(("scale %.3f -> %.3f, nothing asked for it"):format(last, k), false) end
      -- (every jump is kept with what last asked for a change - the culprit may be a call another addon made -
      -- the last 10 of them: a real one late in the session isn't crowded out by the map's own early ones)
      if math.abs(k - last) > last * 0.15 and t - (zt.wheel or 0) > 0.6 then
        local before = {}
        for i = math.max(1, #zt.log - 19), #zt.log do before[#before + 1] = zt.log[i] end
        zt.jumps[#zt.jumps + 1] = { at = ("%.2f scale %.3f -> %.3f, no wheel turn"):format(t, last, k),
          askedBy = unasked and "nothing in the last 0.3 s" or (zt.askedBy or "?"), before = before }
        if #zt.jumps > 10 then table.remove(zt.jumps, 1) end
      end
    end
    last = k
  end)
  m:HookScript("OnShow", function() last = nil; zlog("map opened", false) end)
  m:HookScript("OnHide", function() zlog("map closed", false) end)
  Q:Print(L["Map trace on (it replaces the last one): open the map and zoom in and out until it goes wrong, then /reload and /qc maptrace show to copy it."])
end)
