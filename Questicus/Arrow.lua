-- Questicus waypoint arrow: points at the current step's target, shows the distance and the step.
local Q = Questicus
local L = Q.L
local T, D = Q.T, Q.Data
local A = {}
Q.Arrow = A

local atan2 = math.atan2 or math.atan
local frame

-- the arrow's look (Options > Arrow): one of five shapes (Media\\arrow, arrow2 ... arrow5, all pointing up)
-- and its colour: by where it points (green ahead, gold to the side, red behind), the theme's
-- highlight colour, or a colour of your own from the colour wheel
A.SHAPES = { "Classic", "Chevrons", "Needle", "Dart", "Broad" }
A.COLORS = { { "direction", "By direction" }, { "theme", "Theme colour" }, { "mine", "My colour" } }
function A.Art(n)
  n = n or Q.db.arrow.style or 1
  if type(n) ~= "number" or n < 2 or n > #A.SHAPES then return Q.MEDIA .. "arrow" end
  return Q.MEDIA .. "arrow" .. n
end
local function tint(f)
  local cfg = Q.db.arrow
  local mode = cfg.colorMode or "direction"
  if mode == "theme" then local a = T.c.accent; return a[1], a[2], a[3] end
  if mode == "mine" then local c = cfg.color or { 0.3, 1, 0.45 }; return c[1], c[2], c[3] end
  if f < 0.5 then return 0.3 + f * 1.4, 1, 0.45 - f * 0.5 end
  return 1, 1 - (f - 0.5) * 1.4, 0.2
end
A.Tint = tint

local function build()
  local cfg = Q.db.arrow
  frame = CreateFrame("Button", "QuesticusArrow", UIParent)
  frame:SetSize(64, 64)
  frame:SetScale(cfg.scale or 1)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:RegisterForClicks("RightButtonUp")
  if cfg.at then frame:SetPoint(cfg.at[1], UIParent, cfg.at[1], cfg.at[2], cfg.at[3])
  else frame:SetPoint("TOP", 0, -140) end
  frame:SetScript("OnDragStart", function(s) if not cfg.locked then s:StartMoving() end end)
  frame:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, _, x, y = s:GetPoint()
    cfg.at = { p, x, y }
  end)
  frame:SetScript("OnClick", function() if Q.ShowOptions then Q:ShowOptions() end end)
  frame.glow = frame:CreateTexture(nil, "BACKGROUND")
  frame.glow:SetTexture(Q.MEDIA .. "glow")
  frame.glow:SetPoint("CENTER")
  frame.glow:SetSize(92, 92)
  frame.glow:SetVertexColor(Q.T.c.accent[1], Q.T.c.accent[2], Q.T.c.accent[3], 0.35)
  frame.arrow = frame:CreateTexture(nil, "ARTWORK")
  frame.arrow:SetTexture(A.Art())
  frame.arrow:SetAllPoints()
  frame.here = frame:CreateTexture(nil, "ARTWORK")
  frame.here:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  frame.here:SetSize(40, 40)
  frame.here:SetPoint("CENTER")
  frame.here:Hide()
  frame.skull = frame:CreateTexture(nil, "ARTWORK")
  frame.skull:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
  frame.skull:SetSize(36, 36)
  frame.skull:SetPoint("CENTER")
  frame.skull:Hide()
  frame.dist = T.Text(frame, 13, T.c.text, "OUTLINE")
  frame.dist:SetPoint("TOP", frame, "BOTTOM", 0, -2)
  frame.dist:SetJustifyH("CENTER")
  frame.label = T.Text(frame, 11, T.c.gold, "OUTLINE")
  frame.label:SetPoint("TOP", frame.dist, "BOTTOM", 0, -2)
  frame.label:SetJustifyH("CENTER")
  frame.label:SetWidth(240)
  frame.label:SetWordWrap(false)
  frame:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Questicus arrow"], 0.25, 0.82, 0.79)
    GameTooltip:AddLine(L["Drag to move. Right-click for options."], 1, 1, 1)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local acc = 0
  frame:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc < 0.05 then return end
    acc = 0
    -- on a flight path nothing is measured: "in flight" once, back to normal the moment you land
    if Q.OnTaxi() then
      if not frame.inFlight then
        frame.inFlight = true
        frame.arrow:Hide(); frame.here:Hide(); frame.skull:Hide()
        frame.dist:SetText(L["in flight"])
      end
      return
    end
    frame.inFlight = nil
    A:Update()
  end)
end

local function shortText(s)
  if not s then return "" end
  if s.type == "accept" then return L["Accept: "] .. (s.title or "")
  elseif s.type == "turnin" then return L["Turn in: "] .. (s.title or "")
  elseif s.type == "complete" then
    -- name what the arrow points at: the objective and its quest ("Young Paletusk - Drive Them Back")
    local t = Q.Guide.targetOf
    if t and t.id then
      local info = Q.Quests:Info(t.id)
      local m = Q.Planner.Meta(t.id)
      local l = m and m.lines and m.lines[t.li]
      local what = (l and l.name) or (t.key and t.key:sub(1, 1) ~= "t" and D:Name(t.key)) or nil
      local title = (info and info.title) or ""
      local more = (s.titles and #s.titles > 1) and (" +" .. (#s.titles - 1)) or ""
      return (what and (what .. " - ") or "") .. title .. more
    end
    return (s.titles and s.titles[1] or "Objectives") .. ((s.titles and #s.titles > 1) and (" +" .. (#s.titles - 1)) or "")
  elseif s.type == "buy" then return "Buy at " .. (s.npc or "vendor")
  elseif s.type == "task" then return ((s.task and (s.task.short or s.task.text) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  return ""
end

A.ShortText = shortText

-- while a ghost: where your corpse is (the game's corpse marker, else where you died)
local RECLAIM = 35                       -- close enough to resurrect at the corpse
local function corpse()
  if not (UnitIsGhost and UnitIsGhost("player")) then return end
  if C_DeathInfo and C_DeathInfo.GetCorpseMapPosition and C_Map and C_Map.GetBestMapForUnit then
    local map = C_Map.GetBestMapForUnit("player")
    for _ = 1, 4 do
      if not map then break end
      local ok, pos = pcall(C_DeathInfo.GetCorpseMapPosition, map)
      if ok and pos then
        local mx, my
        if pos.GetXY then mx, my = pos:GetXY() else mx, my = pos.x, pos.y end
        if mx and (mx > 0 or my > 0) then
          local i, x, y = D:WorldPos(map, mx, my)
          if i then return { i = i, x = x, y = y } end
        end
      end
      local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
      map = info and info.parentMapID
      if map == 0 then map = nil end
    end
  end
  return Q.Planner and Q.Planner.deathPos
end
A.Corpse = corpse

-- EverArrow installed: it leads and Questicus' arrow steps back (one arrow on screen). Questicus hands
-- it the route's target through EverArrow's public API (EverArrow:SetTarget, source "Questicus") and
-- puts no waypoint of its own down (Waypoint.lua). Options > Arrow, "Let EverArrow lead" (on by default).
function A.EverArrow()
  if not (Q.db and Q.db.arrow) or Q.db.arrow.everArrow == false then return nil end
  local e = rawget(_G, "EverArrow")
  if type(e) ~= "table" or type(rawget(e, "SetTarget")) ~= "function" or type(rawget(e, "ClearTarget")) ~= "function" then return nil end
  return e
end
local handed                              -- what Questicus last gave EverArrow
local function plain(t) return type(t) == "string" and (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) or t end
-- the step, for EverArrow to show: what to do, its quests, their objectives, why it's on the route
local function stepData(s, title)
  local GD = Q.Guide
  local data = { from = "Questicus", step = GD and GD.focus, title = title }
  if not s then return data end
  data.type = s.type
  data.text = GD.StepText and plain(GD.StepText(s)) or title
  data.quests = s.quests
  data.titles = s.titles or (s.title and { s.title }) or nil
  data.npc = s.npc ~= "?" and s.npc or nil
  local lines = {}
  if GD.ObjectiveLines then for _, l in ipairs(GD.ObjectiveLines(s)) do lines[#lines + 1] = plain(l) end end
  data.objectives = lines
  local why = {}
  for _, w in ipairs(s.why or {}) do why[#why + 1] = plain(w) end
  data.why = why
  data.level = s.qlevel
  return data
end
-- who / what the arrow points at: "c<npc id>" / "o<object id>" (the same keys EverArrow uses)
local function targetKey(p, s)
  local k = p and p.key
  if not k and s and s.type == "complete" then k = Q.Guide.targetOf and Q.Guide.targetOf.key end
  if not k and s and s.point then k = s.point.key end
  if type(k) == "string" and (k:sub(1, 1) == "c" or k:sub(1, 1) == "o") then return k end
end
local function handTo(ea, p, s, title)
  if not p then
    if handed then pcall(ea.ClearTarget, ea, "Questicus"); handed = nil end
    return
  end
  local key = targetKey(p, s)
  local stepKey = s and Q.Waypoint and Q.Waypoint.stepKey and Q.Waypoint.stepKey(s) or ""
  if handed and handed.i == p.i and math.abs(handed.x - p.x) < 3 and math.abs(handed.y - p.y) < 3 and handed.t == title
    and handed.k == key and handed.s == stepKey then return end
  handed = { i = p.i, x = p.x, y = p.y, t = title, k = key, s = stepKey }
  local npcName = s and (s.type == "accept" or s.type == "turnin" or s.type == "buy") and s.npc ~= "?" and s.npc or nil
  if not npcName and key and key:sub(1, 1) == "c" then npcName = D:Name(key) end
  local ok, done = pcall(ea.SetTarget, ea, { source = "Questicus", i = p.i, wx = p.x, wy = p.y, title = title,
    key = key, npcName = npcName, icon = s and Q.Guide.StepIcon and Q.Guide.StepIcon(s) or nil,
    data = stepData(s, title), priority = 60, stay = true, quiet = true })
  if not (ok and done) then handed = nil end
end
function A.HandOff()
  if handed then
    local ea = rawget(_G, "EverArrow")
    if type(ea) == "table" and ea.ClearTarget then pcall(ea.ClearTarget, ea, "Questicus") end
    handed = nil
  end
end

-- layout mode: the arrow stays up with an example on it, so you can see what you move and resize
function A:Preview(on)
  A.preview = on and true or nil
  if not frame then build() end
  if not on then frame:SetAlpha(1) end
  A:Refresh()
end
function A:Update()
  if A.preview then
    frame:Show(); frame:SetAlpha(1)
    frame.here:Hide(); frame.skull:Hide()
    frame.arrow:Show()
    frame.arrow:SetRotation(0.5)
    frame.arrow:SetVertexColor(tint(0.16))
    frame.dist:SetText(L("%d yd", 128))
    frame.label:SetText(L["Example target"])
    return
  end
  local p, s = Q.Guide:Target()
  local here = D:PlayerPos()
  local body = corpse()
  if body then p, s = body, nil end
  -- EverArrow leads: Questicus' arrow is there but unseen (its updates keep EverArrow on the route)
  local ea = A.EverArrow()
  if ea then
    frame:Show(); frame:SetAlpha(0); frame:EnableMouse(false); A.ceded = true
    local off = Q.CollectOnly and Q.CollectOnly()
    handTo(ea, (not off) and p or nil, (not body) and s or nil, body and L["Your corpse"] or shortText(s))
    return
  elseif A.ceded then
    A.ceded = nil; A.HandOff()
    frame:SetAlpha(1); frame:EnableMouse(true)
  end
  if not p or not here or not Q.db.arrow.shown or (Q.CollectOnly and Q.CollectOnly()) then frame:Hide(); return end
  frame:Show()
  frame.label:SetText(body and L["Your corpse"] or shortText(s))
  -- on a flight: where to and how long is left - no arrow (the bird does the flying)
  if Q.OnTaxi and Q.OnTaxi() then
    local to, left = Q.Flight and Q.Flight.InFlight and Q.Flight:InFlight()
    frame.arrow:Hide(); frame.skull:Hide(); frame.here:Hide()
    frame.label:SetText(L["In flight"] .. (to and (" to " .. (to.name:match("^(.-),") or to.name)) or ""))
    frame.dist:SetText(left and (left >= 60 and L("about %dm %02ds left", math.floor(left / 60), math.floor(left % 60))
      or L("about %ds left", math.floor(left))) or (L["then: "] .. shortText(s)))
    return
  end
  if p.i ~= here.i then
    frame.arrow:Hide(); frame.here:Hide(); frame.skull:Hide()
    frame.dist:SetText(body and L["corpse is in another zone or instance"] or L["other continent"])
    return
  end
  local d = D.Dist(here, p)
  -- the step's mob is right in front of you: no direction to a marker, just say so
  local v = s and s.type == "complete" and Q.Guide.inView
  if v then
    -- in view (its nameplate carries the skull): no direction - the game won't tell an addon where a
    -- mob stands, and the nearest spawn marker is often not the one it's on, so an arrow would lead away
    frame.arrow:Hide(); frame.here:Hide(); frame.skull:Show()
    frame.dist:SetText((D:Name(v.src) or "target") .. (v.close and L[" - right here"] or L[" in view - go for the skull"]))
    return
  end
  frame.skull:Hide()
  -- aim along the less obstructed path (Nav.lua), not straight through walls and water
  -- (close by - within sight - straight at it: a detour along ground walked before would point you
  -- away from a target you can see)
  local walled = Q.Nav and Q.Nav.HitsWall and Q.Nav.HitsWall(here.i, here.x, here.y, p.x, p.y)
  local wp = ((d > 80 or walled or body) and Q.Nav and Q.Nav:Next(here, p)) or p
  local dx, dy = wp.x - here.x, wp.y - here.y
  if body and d < RECLAIM then
    frame.arrow:Hide(); frame.here:Show()
    frame.dist:SetText(L["at your corpse - resurrect"])
    return
  end
  -- "here" only when you're really on it (the spot's own check starts there: Spots.lua)
  if d < 5 then
    frame.arrow:Hide(); frame.here:Show()
    frame.dist:SetText("here")
    return
  end
  frame.here:Hide(); frame.arrow:Show()
  local facing = GetPlayerFacing and GetPlayerFacing()
  if not facing then
    frame.arrow:SetRotation(0)
    frame.dist:SetText(L("%d yd", math.floor(d)))
    return
  end
  local rel = atan2(dy, dx) - facing
  frame.arrow:SetRotation(rel)
  -- green straight ahead, gold to the side, red behind
  local a = math.abs(((rel + math.pi) % (2 * math.pi)) - math.pi)
  local f = a / math.pi
  frame.arrow:SetVertexColor(tint(f))
  frame.dist:SetText(L("%d yd", math.floor(d)))
end

function A:Refresh()
  if not frame then build() end
  frame:SetScale(Q.db.arrow.scale or 1)
  frame.arrow:SetTexture(A.Art())
  frame.glow:SetVertexColor(T.c.accent[1], T.c.accent[2], T.c.accent[3], 0.35)
  A:Update()
end
Q:On("QC_LOOK", function() if frame then A:Refresh() end end)

Q:On("QC_TARGET_CHANGED", function() if Q.char and Q.char.surveyDone then A:Refresh() end end)
Q:On("QC_PLAN_UPDATED", function() if Q.char and Q.char.surveyDone and Q.db.arrow.shown then A:Refresh() end end)
function Q:ToggleArrow()
  Q.db.arrow.shown = not Q.db.arrow.shown
  A:Refresh()
end
Q:Command("arrow", "show / hide the arrow", function()
  Q.db.arrow.shown = not Q.db.arrow.shown
  A:Refresh()
end)
