-- Questicus Ellesmere mode: with EllesmereUI installed, Questicus becomes part of it, through
-- EllesmereUI's documented APIs for other addons (EllesmereUI\SKINNING_API.md, PLUGINS_API.md):
--  * Look (Skinning API, RegisterSkin "Questicus"): EllesmereUI's accent colour, panel colour and font
--    on every Questicus window, square corners, repainted live when you change EllesmereUI's look
--    (S.OnLooksChanged). Turned off per addon in EllesmereUI (its third-party skinning setting) or here.
--  * Options (Plugin API, RegisterPlugin "Questicus"): a Questicus section in EllesmereUI's options.
--  * Unlock Mode (MakeUnlockElement / RegisterUnlockElements): the guide, the arrow, the quest tracker,
--    the pop-ups and the boss tracker move with everything else; their cog opens Questicus' section;
--    the guide and an example arrow show while Unlock Mode is open (RegisterUnlockModeListener).
--  * Quest tracker: EllesmereUI's tracker shows your quests (Questicus keeps the route's watched, the
--    current step's first) and the rows of its Custom Quest Tracker (WoW Forever) show each quest's
--    route step and Spoken's play button (RegisterQuestTrackerRow); or Questicus' own tracker, in EllesmereUI's look.
-- Q.db.ellesmere = false (Options > Look, /qc ellesmere) keeps Questicus as it is.
local Q = Questicus
local L = Q.L
local T = Q.T
local EM = {}
Q.Ellesmere = EM
local PLUGIN = "Questicus"

local function EUI()
  if rawget(_G, "EUI_CLIENT_BLOCKED") then return nil end
  local e = rawget(_G, "EllesmereUI")
  return type(e) == "table" and e or nil
end
function EM.Present() return EUI() ~= nil end
-- the mode (Unlock Mode, options section, quest tracker): EllesmereUI is there and it isn't off here
function EM.On() return EUI() ~= nil and Q.db ~= nil and Q.db.ellesmere ~= false end
-- the look: the mode, and EllesmereUI skins Questicus (its skin callback ran; it doesn't while the
-- player has third-party skinning off for Questicus over there)
function EM.Look() return EM.On() and EM.skin ~= nil end
function EM.HasTracker() return type(rawget(_G, "EllesmereUIQuestTracker")) == "table" end
-- whose quest tracker: "ellesmere" (EllesmereUI's, with Questicus' route step and menu on each
-- row - the default when EllesmereUI's quest tracker is installed, user 2026-12-08) or "questicus"
-- (Questicus' own, in EllesmereUI's look: its route menu, dungeon boxes, focus ...)
function EM.TrackerChoice()
  local db = Q.db
  if db and not db.ellesmereTracker2 then
    -- (0.9.040 made EllesmereUI's the default: back to Questicus' own once)
    db.ellesmereTracker2 = true
    if db.ellesmereTracker == "ellesmere" then db.ellesmereTracker = nil end
  end
  local c = db and db.ellesmereTracker
  if c == "questicus" or c == "ellesmere" then return c end
  return EM.HasTracker() and "ellesmere" or "questicus"
end
function EM.UseTheirTracker() return EM.On() and EM.HasTracker() and EM.TrackerChoice() == "ellesmere" end

-- ------------------------------------------------------------------ the look (Skinning API getters)
local function get(name)
  local S = EM.skin
  if not S then return end
  -- (S is EllesmereUI's per-addon facade: its getters come through its metatable, so a plain index)
  local okf, fn = pcall(function() return S[name] end)
  if not okf or type(fn) ~= "function" then return end
  local ok, a, b, c, d = pcall(fn)
  if ok then return a, b, c, d end
end
function EM.Accent()
  local r, g, b = get("GetAccentColor")
  if not r then
    local e = EUI()
    local fn = e and rawget(e, "GetAccentColor")
    if type(fn) == "function" then
      local ok, a1, a2, a3 = pcall(fn)
      if ok then r, g, b = a1, a2, a3 end
    end
  end
  if type(r) == "number" then return r, g, b end
  return 12 / 255, 210 / 255, 157 / 255
end
function EM.Font()
  local path = get("GetFont")
  if type(path) == "string" and path ~= "" then return path end
end
-- Questicus' palette in EllesmereUI's colours: its house panel fill (neutral dark grey), its darker
-- inset for title bars, its grey window edge, its accent for highlights, quest titles in the yellow of
-- EllesmereUI's quest tracker, white text, green for what's done
function EM.Colors()
  local r, g, b = EM.Accent()
  local pr, pg, pb, pa = get("GetPanelColor")
  if type(pr) ~= "number" then pr, pg, pb, pa = 0.08, 0.08, 0.08, 0.92 end
  pa = math.max(0.80, pa or 0.92)
  local function k(x, f) return math.max(0, math.min(1, x * f)) end
  return {
    bg = { pr, pg, pb, pa }, bg2 = { k(pr, 1.4), k(pg, 1.4), k(pb, 1.4), 0.95 }, line = { 0.2, 0.2, 0.2, 1 },
    accent = { r, g, b }, gold = { 1, 0.91, 0.471 }, text = { 1, 1, 1 }, dim = { 0.6, 0.6, 0.6 },
    good = { 0.251, 1, 0.349 }, head1 = { k(pr, 0.6), k(pg, 0.6), k(pb, 0.6) }, head2 = { k(pr, 0.5), k(pg, 0.5), k(pb, 0.5) },
  }
end

local function onSkin(S)
  EM.skin = S
  if S.OnLooksChanged then
    pcall(S.OnLooksChanged, function() if EM.Look() then Q.After(0, function() T.Apply(); EM.RefreshRows() end) end end)
  end
  if Q.db then EM.Apply() end
end

-- ------------------------------------------------------------------ options (Plugin API)
local function W() local e = EUI(); return e and e.Widgets end
local function row(fn, ...)
  if type(fn) ~= "function" then return 0 end
  local ok, _, h = pcall(fn, ...)
  return ok and (tonumber(h) or 30) or 0
end
local pages = {}
pages.General = function(parent, y)
  local w, db = W(), Q.db
  y = y - row(w.SectionHeader, w, parent, L["Guide"], y)
  y = y - row(w.Toggle, w, parent, L["Show the guide window"], y, function() return db.guide.shown end, function(v)
    db.guide.shown = v
    if v then Q:ShowGuide() elseif Q.Guide.Frame() then Q.Guide.Frame():Hide() end
  end)
  y = y - row(w.WideButton, w, parent, L["Rebuild route"], y, function() Q.Planner:Build() end)
  if EM.HasTracker() then
    y = y - row(w.SectionHeader, w, parent, L["Quest tracker"], y)
    y = y - row(w.Dropdown, w, parent, L["Quest tracker"], y, { ellesmere = L["EllesmereUI's"], questicus = L["Questicus'"] },
      EM.TrackerChoice, function(v) db.ellesmereTracker = v; EM.Apply() end, { "ellesmere", "questicus" })
  end
  y = y - row(w.SectionHeader, w, parent, L["Automation"], y)
  y = y - row(w.Toggle, w, parent, L["Accept route quests automatically"], y,
    function() return Q.prefs.autoAccept end, function(v) Q.prefs.autoAccept = v end)
  y = y - row(w.Toggle, w, parent, L["Hand in quests automatically"], y,
    function() return Q.prefs.autoTurnIn end, function(v) Q.prefs.autoTurnIn = v end)
  y = y - row(w.SectionHeader, w, parent, L["More"], y)
  y = y - row(w.WideButton, w, parent, L["All Questicus options"], y, function()
    local e = EUI()
    if e and e.Toggle then pcall(e.Toggle, e) end      -- (EllesmereUI's window closes; Questicus' opens)
    Q:ShowOptions()
  end)
  return math.abs(y)
end
pages.Arrow = function(parent, y)
  local w, a = W(), Q.db.arrow
  local shapes, order = {}, {}
  for i, name in ipairs(Q.Arrow.SHAPES) do shapes[i] = L[name]; order[i] = i end
  local colors, corder = {}, {}
  for i, c in ipairs(Q.Arrow.COLORS) do colors[c[1]] = L[c[2]]; corder[i] = c[1] end
  y = y - row(w.SectionHeader, w, parent, L["Arrow"], y)
  y = y - row(w.Toggle, w, parent, L["Show the arrow"], y, function() return a.shown end, function(v) a.shown = v; Q.Arrow:Refresh() end)
  y = y - row(w.Dropdown, w, parent, L["Shape"], y, shapes, function() return a.style or 1 end, function(v) a.style = v; Q.Arrow:Refresh() end, order)
  y = y - row(w.Dropdown, w, parent, L["Colour"], y, colors, function() return a.colorMode or "direction" end,
    function(v) a.colorMode = v; Q.Arrow:Refresh() end, corder)
  y = y - row(w.Slider, w, parent, L["Size"], y, 0.6, 2.5, 0.05, function() return a.scale or 1 end, function(v) a.scale = v; Q.Arrow:Refresh() end)
  return math.abs(y)
end
pages["Heads up"] = function(parent, y)
  local w, h = W(), Q.Arrow.HudCfg()
  y = y - row(w.SectionHeader, w, parent, L["Heads up"], y)
  y = y - row(w.Toggle, w, parent, L["Show the heads up"], y, function() return h.shown end, function(v) h.shown = v; Q.Arrow:Refresh() end)
  y = y - row(w.SectionHeader, w, parent, L["What it shows"], y)
  for _, it in ipairs(Q.Arrow.HUD_PARTS) do
    y = y - row(w.Toggle, w, parent, L[it[2]], y, function() return h[it[1]] end, function(v) h[it[1]] = v; Q.Arrow:Refresh() end)
  end
  y = y - row(w.Slider, w, parent, L["Size"], y, 0.6, 2, 0.05, function() return h.scale or 1 end, function(v) h.scale = v; Q.Arrow:Refresh() end)
  return math.abs(y)
end
pages.Highlights = function(parent, y)
  local w, G = W(), Q.Glow
  y = y - row(w.SectionHeader, w, parent, L["Highlights"], y)
  y = y - row(w.Toggle, w, parent, L["Highlights on"], y, function() return G.cfg().on end, function(v) G.SetOn(v) end)
  y = y - row(w.Slider, w, parent, L["Fade out when this close"], y, 0, 10, 0.5,
    function() return G.cfg().fadeNear or 2 end, function(v) G.cfg().fadeNear = v end)
  y = y - row(w.Slider, w, parent, L["Fade in from"], y, 0, 40, 1,
    function() return G.cfg().fadeFar or 0 end, function(v) G.cfg().fadeFar = v end)
  y = y - row(w.WideButton, w, parent, L["All highlight settings"], y, function() G.ShowSettings(true) end)
  return math.abs(y)
end
local PAGE_ORDER = { "General", "Arrow", "Heads up", "Highlights" }
local function registerPlugin()
  local e = EUI()
  if EM.plugin ~= nil or not (e and e.RegisterPlugin) then return end
  local ok, done = pcall(e.RegisterPlugin, PLUGIN, {
    label = "Questicus",
    modules = { {
      key = "Questicus", title = "Questicus",
      description = L["Your questing guide: route, arrow, tracker and highlights."],
      pages = PAGE_ORDER,
      buildPage = function(name, parent, yOffset)
        local fn = pages[name]
        return fn and fn(parent, yOffset or 0) or 0
      end,
    } },
  })
  EM.plugin = (ok and done) and true or false
end
function EM.OpenOptions(page)
  local e = EUI()
  if not (EM.On() and EM.plugin and e and e.OpenPlugin) then return false end
  local ok, done = pcall(e.OpenPlugin, PLUGIN, "Questicus", page)
  return ok and done and true or false
end

-- ------------------------------------------------------------------ Unlock Mode
local registered
local function register()
  local e = EUI()
  if registered or not (e and e.RegisterUnlockElements and e.MakeUnlockElement and Q.Layout and Q.Layout.ELEMS) then return end
  registered = true
  local LM = Q.Layout
  local moduleKey
  if EM.plugin and e.GetPluginModuleKey then
    local ok, k = pcall(e.GetPluginModuleKey, PLUGIN, "Questicus")
    if ok and type(k) == "string" then moduleKey = k end
  end
  local list = {}
  for i, el in ipairs(LM.ELEMS) do
    local opts = {
      key = "Questicus_" .. el.key,
      label = "Questicus: " .. L[el.label],
      group = "Questicus",
      order = i,
      noInitHook = true,               -- (Questicus places its frames itself)
      getFrame = function() return el.frame() end,
      getSize = function() return el.size() end,
      isHidden = function() return el.key == "tracker" and EM.UseTheirTracker() end,
      loadPos = function()
        local at = LM.Spot(el)
        if not at then return nil end
        return { point = at[1], relPoint = at[1], x = at[2], y = at[3] }
      end,
      savePos = function(_, point, relPoint, x, y)
        if not point then return end
        local f = el.frame()
        if f then
          -- put it there, then keep the spot the way Questicus keeps every spot (its top left corner)
          pcall(function()
            f:ClearAllPoints()
            f:SetPoint(point, UIParent, relPoint or point, x or 0, y or 0)
          end)
          local s = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
          local left, top = f:GetLeft(), f:GetTop()
          if left and top then
            local sc = LM.ScaleOf(el)
            LM.SetSpot(el, { "TOPLEFT", left * s / sc, (top * s - (UIParent:GetHeight() or 900)) / sc })
            return
          end
        end
        LM.SetSpot(el, { point, x or 0, y or 0 })
      end,
      clearPos = function() LM.SetSpot(el, nil) end,
      applyPos = function() LM.Apply(el) end,
      elementOptions = moduleKey and { module = moduleKey, page = (el.key == "arrow" and "Arrow") or (el.key == "headsup" and "Heads up") or "General" } or nil,
    }
    local ok, made = pcall(e.MakeUnlockElement, opts)
    list[#list + 1] = (ok and type(made) == "table") and made or opts
  end
  pcall(e.RegisterUnlockElements, e, list, PLUGIN)
  -- while Unlock Mode is open: the guide, and the arrow with an example, so you see what you move
  if e.RegisterUnlockModeListener then
    pcall(e.RegisterUnlockModeListener, e, PLUGIN, function(active)
      if not EM.On() then return end
      if active then
        local f = rawget(_G, "QuesticusGuide")
        EM.guideWas = { f and f:IsShown() or false, Q.db.guide.shown }
        pcall(Q.ShowGuide, Q)
        if Q.Arrow and Q.Arrow.Preview then pcall(Q.Arrow.Preview, Q.Arrow, true) end
      else
        if Q.Arrow and Q.Arrow.Preview then pcall(Q.Arrow.Preview, Q.Arrow, false) end
        local was, f = EM.guideWas, rawget(_G, "QuesticusGuide")
        if was and not was[1] and f then f:Hide(); Q.db.guide.shown = was[2] end
        EM.guideWas = nil
      end
    end)
  end
end
-- Questicus' "Edit layout": EllesmereUI's Unlock Mode instead (true when it opened)
function EM.OpenUnlock()
  local e = EUI()
  if not (EM.On() and e and e.ToggleUnlockMode) then return false end
  register()
  local o = rawget(_G, "QuesticusOptions")
  if o then o:Hide() end
  return (pcall(e.ToggleUnlockMode, e))
end

-- ------------------------------------------------------------------ the quest tracker
local MAX_WATCH = 25
local QUEST = { accept = true, complete = true, turnin = true }
-- the quests a route step is about (steps carry them in .quests)
local function questsOf(st)
  if not (st and QUEST[st.type]) then return nil end
  return type(st.quests) == "table" and st.quests or (tonumber(st.id) and { tonumber(st.id) }) or nil
end
EM.QuestsOf = questsOf
local function focusIndex() return (Q.Guide and tonumber(Q.Guide.focus)) or 1 end
-- EllesmereUI's tracker shows watched quests: the quests of your route are watched (in route order,
-- the current step's first)
function EM.WatchRoute()
  if not EM.UseTheirTracker() or (InCombatLockdown and InCombatLockdown()) then return end
  local QL = C_QuestLog
  if not (QL and QL.AddQuestWatch and QL.GetLogIndexForQuestID) then return end
  local seen, order = {}, {}
  local steps = Q.Planner and Q.Planner.steps or {}
  local function add(st)
    for _, q in ipairs(questsOf(st) or {}) do
      local id = tonumber(q)
      if id and not seen[id] and #order < MAX_WATCH and QL.GetLogIndexForQuestID(id) then seen[id] = true; order[#order + 1] = id end
    end
  end
  add(steps[focusIndex()])
  for i = focusIndex(), #steps do
    if #order >= MAX_WATCH then break end
    add(steps[i])
  end
  for _, id in ipairs(order) do
    local watched = QL.GetQuestWatchType and QL.GetQuestWatchType(id)
    if not watched then pcall(QL.AddQuestWatch, id) end
  end
end
-- which route step a quest comes up in next (as the guide numbers them), and the step you're on
local stepOf, nowOf = {}, {}
local function indexRoute()
  stepOf, nowOf = {}, {}
  local steps = Q.Planner and Q.Planner.steps or {}
  local f = focusIndex()
  for _, q in ipairs(questsOf(steps[f]) or {}) do nowOf[tonumber(q) or 0] = true end
  for i = f, #steps do
    for _, q in ipairs(questsOf(steps[i]) or {}) do
      local id = tonumber(q)
      if id and not stepOf[id] then stepOf[id] = { i = i, type = steps[i].type } end
    end
  end
end
local marks = {}
EM.marks = marks
local function trackerRow(slot, questID)
  local m = marks[slot]
  if not m then
    m = CreateFrame("Button", nil, slot)
    m:SetAllPoints(slot)
    m.text = m:CreateFontString(nil, "OVERLAY")
    m.text:SetFont(EM.Font() or T.FONT, 11, "OUTLINE")
    m.text:SetPoint("RIGHT", -2, 0)
    m.text:SetJustifyH("RIGHT")
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    m:SetScript("OnClick", function(self, btn)
      if not self.quest or not Q.Tracker then return end
      -- right-click: Questicus' quest menu (focus, add to / leave out of the route, share ...)
      if btn == "RightButton" and Q.Tracker.Menu then Q.Tracker:Menu(self.quest, self); return end
      if Q.Tracker.Focus then Q.Tracker:Focus(self.quest) end
    end)
    m:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine("Questicus", EM.Accent())
      if self.now then GameTooltip:AddLine(L["The step you're on"], 1, 1, 1)
      elseif self.step then GameTooltip:AddLine(L("Route step %d", self.step), 1, 1, 1)
      else GameTooltip:AddLine(L["Not on your route"], 1, 1, 1) end
      local what = ({ accept = L["Accept: "], turnin = L["Turn in: "] })[self.kind or ""]
      if what and not self.now then GameTooltip:AddLine((what:gsub(":%s*$", "")), 0.8, 0.8, 0.8) end
      GameTooltip:AddLine(L["Click: go here first"], 0.7, 0.7, 0.7)
      GameTooltip:AddLine(L["Right-click: Questicus' quest menu"], 0.7, 0.7, 0.7)
      GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    marks[slot] = m
  end
  local now = EM.On() and nowOf[questID] or nil
  local st = EM.On() and stepOf[questID] or nil
  local step = st and st.i
  m.quest, m.step, m.now, m.kind = questID, step, now, st and st.type
  if now then
    m.text:SetText("NOW")
    m.text:SetTextColor(EM.Accent())
  elseif step then
    m.text:SetText("#" .. step)
    m.text:SetTextColor(0.7, 0.7, 0.7)
  else
    m.text:SetText("+")
    m.text:SetTextColor(0.5, 0.5, 0.5)
  end
  -- Spoken's play button at the slot's right end (when Spoken has the quest and its tracker buttons
  -- are on); the route step moves left of it
  local spoken = Q.Spoken and Q.Spoken.DressSlot and Q.Spoken.DressSlot(slot, EM.On() and questID or nil)
  m.text:ClearAllPoints()
  m.text:SetPoint("RIGHT", slot, "RIGHT", spoken and -16 or -2, 0)
  m:SetShown(EM.On() and true or false)
end
local rowsRegistered
local function registerRows()
  local e = EUI()
  if rowsRegistered or not (e and e.RegisterQuestTrackerRow) then return end
  local ok, done = pcall(e.RegisterQuestTrackerRow, PLUGIN, trackerRow, 44)
  rowsRegistered = ok and done and true or false
  if rowsRegistered then indexRoute() end
end
function EM.RefreshRows()
  local e = EUI()
  if rowsRegistered and e and e.RefreshQuestTrackerRows then indexRoute(); pcall(e.RefreshQuestTrackerRows) end
end

-- ------------------------------------------------------------------ switching on
function EM.Apply()
  if not EM.Present() then return end
  if EM.On() then register(); registerRows() end
  T.Apply()
  if Q.Tracker then
    if Q.Tracker.Refresh then pcall(Q.Tracker.Refresh, Q.Tracker) end
    if Q.Tracker.ApplyBlizzard then pcall(Q.Tracker.ApplyBlizzard, Q.Tracker) end
  end
  EM.WatchRoute()
  EM.RefreshRows()
end

-- registering is free (nothing runs while EllesmereUI's skinning is off for Questicus)
do
  local e = EUI()
  if e and e.RegisterSkin then pcall(e.RegisterSkin, PLUGIN, onSkin) end
  registerPlugin()
end
Q:On("PLAYER_LOGIN", function() Q.After(1.5, EM.Apply) end)
local function routeChanged()
  if EM.On() then Q.Throttle("emwatch", 1, function() EM.WatchRoute(); EM.RefreshRows() end) end
end
Q:On("QC_TARGET_CHANGED", routeChanged)
Q:On("QC_PLAN_UPDATED", routeChanged)
Q:On("PLAYER_REGEN_ENABLED", routeChanged)
Q:Command("ellesmere", "Ellesmere mode on / off (with EllesmereUI installed)", function()
  if not EM.Present() then Q:Print(L["EllesmereUI isn't installed."]) return end
  Q.db.ellesmere = Q.db.ellesmere == false
  Q:Print(L["Ellesmere mode: "] .. (EM.On() and L["on"] or L["off"]) .. L[" - /reload to redraw every window."])
  EM.Apply()
end)
