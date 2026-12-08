-- Questicus Ellesmere mode: with EllesmereUI installed, Questicus becomes part of it.
--  * Look: EllesmereUI's accent colour (it follows EUI's theme), its flat dark panels, its font and
--    square corners on every Questicus window (Theme.lua T.Apply asks EM.Colors / EM.Font).
--  * Unlock Mode: the guide, the arrow, the quest tracker, the pop-ups and the boss tracker are elements
--    of EllesmereUI's Unlock Mode, moved and snapped with everything else; Questicus' own
--    "Edit layout" opens it (Layout.lua).
--  * Quest tracker: EllesmereUI's quest tracker (the game's tracker, skinned by EUI) shows your quests
--    and Questicus keeps the quests of your route watched in it, the current step's first; or
--    Questicus' own tracker in EllesmereUI's look (Options > Look).
-- On by default when EllesmereUI is installed (Q.db.ellesmere = false turns it off). EllesmereUI's
-- options window only takes its own modules, so Questicus' settings stay in Questicus' window.
local Q = Questicus
local L = Q.L
local EM = {}
Q.Ellesmere = EM

local function EUI() local e = _G.EllesmereUI; return type(e) == "table" and e or nil end
function EM.Present() return EUI() ~= nil end
function EM.On() return EUI() ~= nil and Q.db ~= nil and Q.db.ellesmere ~= false end
-- EllesmereUI's quest tracker module is loaded (its skin over the game's tracker)
function EM.HasTracker() return type(_G.EllesmereUIQuestTracker) == "table" end
-- whose quest tracker: "ellesmere" (EUI's, the default when it has one) or "questicus" (Questicus' own)
function EM.TrackerChoice()
  local c = Q.db and Q.db.ellesmereTracker
  if c == "questicus" or c == "ellesmere" then return c end
  return EM.HasTracker() and "ellesmere" or "questicus"
end
function EM.UseTheirTracker() return EM.On() and EM.TrackerChoice() == "ellesmere" end

-- ------------------------------------------------------------------ the look
function EM.Accent()
  local e = EUI()
  local g = e and e.ELLESMERE_GREEN
  if type(g) == "table" and g.r then return g.r, g.g, g.b end
  return 12 / 255, 210 / 255, 157 / 255
end
function EM.Font()
  local e = EUI()
  if e and e.GetFontPath then
    local ok, path = pcall(e.GetFontPath)
    if ok and type(path) == "string" and path ~= "" then return path end
  end
  return e and e.EXPRESSWAY or nil
end
-- EllesmereUI's palette (its panel background 0.05 / 0.07 / 0.09, white text, a faint white border,
-- titles and highlights in its accent colour, completed objectives in its green)
function EM.Colors()
  local r, g, b = EM.Accent()
  return {
    bg = { 0.05, 0.07, 0.09, 0.95 }, bg2 = { 0.08, 0.10, 0.12, 0.97 }, line = { 1, 1, 1, 0.12 },
    accent = { r, g, b }, gold = { r, g, b }, text = { 1, 1, 1 }, dim = { 0.6, 0.6, 0.6 },
    good = { 0.251, 1, 0.349 }, head1 = { 0.08, 0.10, 0.12 }, head2 = { 0.05, 0.07, 0.09 },
  }
end

-- follow EllesmereUI's accent colour when you change its theme
local function hookAccent()
  local e = EUI()
  if not (e and e.RegAccent) or EM.accentHooked then return end
  EM.accentHooked = true
  pcall(e.RegAccent, { type = "callback", fn = function() if EM.On() then Q.After(0, Q.T.Apply) end end })
end

-- ------------------------------------------------------------------ Unlock Mode
local registered
local function register()
  local e = EUI()
  if registered or not (e and e.RegisterUnlockElements and Q.Layout and Q.Layout.ELEMS) then return end
  registered = true
  local LM = Q.Layout
  local list = {}
  for i, el in ipairs(LM.ELEMS) do
    local key = "Questicus_" .. el.key
    list[#list + 1] = {
      key = key,
      label = "Questicus: " .. L[el.label],
      group = "Questicus",
      order = 900 + i,
      noResize = true,               -- (sizes: its settings in Questicus, or Questicus' layout mode)
      getFrame = function() return el.frame() end,
      getSize = function() return el.size() end,
      getScale = function() return LM.ScaleOf(el) end,
      loadPosition = function()
        local at = LM.Spot(el)
        if not at then return nil end
        return { point = at[1], relPoint = at[1], x = at[2], y = at[3], scale = LM.ScaleOf(el) }
      end,
      savePosition = function(_, point, relPoint, x, y, scale)
        if not point then return end
        if scale and el.scaleKey then LM.SetScale(el, scale) end
        local f = el.frame()
        if f then
          -- put it there, then keep the spot the way Questicus keeps every spot (top left corner)
          pcall(function()
            f:SetScale(LM.ScaleOf(el))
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
      clearPosition = function() LM.SetSpot(el, nil) end,
      applyPosition = function() LM.Apply(el) end,
    }
  end
  pcall(e.RegisterUnlockElements, e, list)
end
-- Questicus' "Edit layout": EllesmereUI's Unlock Mode instead (true when it opened)
function EM.OpenUnlock()
  local e = EUI()
  if not (EM.On() and e) then return false end
  register()
  if e.ToggleUnlockMode then
    if _G.QuesticusOptions then _G.QuesticusOptions:Hide() end
    local ok = pcall(e.ToggleUnlockMode, e)
    return ok
  end
  return false
end

-- ------------------------------------------------------------------ the quest tracker
-- the quests of your route (in route order, the current step's first) are watched in the game's
-- tracker, which EllesmereUI draws; Questicus' own tracker steps aside
local MAX_WATCH = 25
function EM.WatchRoute()
  if not EM.UseTheirTracker() or (InCombatLockdown and InCombatLockdown()) then return end
  local QL = C_QuestLog
  if not (QL and QL.AddQuestWatch and QL.GetLogIndexForQuestID) then return end
  local P = Q.Planner
  local seen, order = {}, {}
  local _, s = Q.Guide and Q.Guide.Target and Q.Guide:Target()
  local QUEST = { accept = true, complete = true, turnin = true }
  local function add(st)
    local id = st and QUEST[st.type] and tonumber(st.id)
    if id and not seen[id] and QL.GetLogIndexForQuestID(id) then seen[id] = true; order[#order + 1] = id end
  end
  add(s)
  for _, st in ipairs(P and P.steps or {}) do
    if #order >= MAX_WATCH then break end
    add(st)
  end
  for _, id in ipairs(order) do
    local watched = QL.GetQuestWatchType and QL.GetQuestWatchType(id)
    if not watched then pcall(QL.AddQuestWatch, id) end
  end
end

-- ------------------------------------------------------------------ switching on
function EM.Apply()
  if not EM.Present() then return end
  hookAccent()
  if EM.On() then register() end
  Q.T.Apply()
  if Q.Tracker then
    if Q.Tracker.Refresh then pcall(Q.Tracker.Refresh, Q.Tracker) end
    if Q.Tracker.ApplyBlizzard then pcall(Q.Tracker.ApplyBlizzard, Q.Tracker) end
  end
  EM.WatchRoute()
end
Q:On("PLAYER_LOGIN", function() Q.After(1.5, EM.Apply) end)
Q:On("QC_TARGET_CHANGED", function() if EM.UseTheirTracker() then Q.Throttle("emwatch", 1, EM.WatchRoute) end end)
Q:On("QC_PLAN_UPDATED", function() if EM.UseTheirTracker() then Q.Throttle("emwatch", 1, EM.WatchRoute) end end)
Q:On("PLAYER_REGEN_ENABLED", function() if EM.UseTheirTracker() then Q.Throttle("emwatch", 1, EM.WatchRoute) end end)
Q:Command("ellesmere", "Ellesmere mode on / off (with EllesmereUI installed)", function()
  if not EM.Present() then Q:Print(L["EllesmereUI isn't installed."]) return end
  Q.db.ellesmere = Q.db.ellesmere == false
  Q:Print(L["Ellesmere mode: "] .. (EM.On() and L["on"] or L["off"]) .. L[" - /reload to redraw every window."])
  EM.Apply()
end)
