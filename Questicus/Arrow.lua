-- Questicus -> EverArrow: EverArrow (it comes with Questicus and is required) does all the way-finding -
-- the arrow, the heads up, the line on the world map and the minimap, the marker in the world. Questicus
-- hands it the route's target (the step you're on, or your corpse while you're a ghost) through
-- EverArrow's public API (EverArrow:SetTarget, source "Questicus") with the step's own information.
-- Questicus has no arrow, pathing or waypoint marker of its own any more (user 2026-12-10).
local Q = Questicus
local L = Q.L
local D = Q.Data
local A = {}
Q.Arrow = A

-- EverArrow's walking map for Questicus' own drawing (the route lines on the world map and the minimap, the guide's
-- path): its Nav reads ForeverDB_Nav (the continents) and ForeverDB_Nav_Instances (dungeons, raids, battlegrounds),
-- so Questicus' lines follow the same way as EverArrow's arrow. Read only - nothing of Questicus' goes into it.
local function eaNav()
  local ea = _G.EverArrow
  local n = type(ea) == "table" and ea.Nav
  return type(n) == "table" and n or nil
end
if not Q.Nav and eaNav() then
  local NV = { ea = true }
  function NV:Route(a, b)
    local n = eaNav()
    if not (n and n.Route and a and b) then return nil end
    local ok, p = pcall(n.Route, n, a, b)
    return ok and type(p) == "table" and p or nil
  end
  function NV.HitsWall(...)
    local n = eaNav()
    if not (n and n.HitsWall) then return false end
    local ok, r = pcall(n.HitsWall, ...)
    return ok and r or false
  end
  function NV:Forget() end
  Q.Nav = NV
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

-- EverArrow itself (nil only if it failed to load - Questicus.toc requires it)
function A.EverArrow()
  local e = rawget(_G, "EverArrow")
  if type(e) ~= "table" or type(rawget(e, "SetTarget")) ~= "function" or type(rawget(e, "ClearTarget")) ~= "function" then return nil end
  return e
end
A.ceded = true                  -- (EverArrow reads this: Questicus never shows an arrow / heads up of its own)

local handed                    -- what Questicus last gave EverArrow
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
local function stepKey(s) return s and ((s.type or "") .. ":" .. table.concat(s.quests or {}, ",")) or "" end
-- the objectives' counts: a change re-sends the step (same spot and title - EverArrow keeps leading)
local function objSig(s)
  if not (s and s.type == "complete" and Q.Guide.ObjectiveLines) then return "" end
  local ok, lines = pcall(Q.Guide.ObjectiveLines, s)
  return ok and type(lines) == "table" and table.concat(lines, "|") or ""
end
local function handTo(ea, p, s, title)
  if not p then
    if handed then pcall(ea.ClearTarget, ea, "Questicus"); handed = nil end
    return
  end
  local key = targetKey(p, s)
  local sk, os = stepKey(s), objSig(s)
  if handed and handed.i == p.i and math.abs(handed.x - p.x) < 3 and math.abs(handed.y - p.y) < 3 and handed.t == title
    and handed.k == key and handed.s == sk and handed.o == os then return end
  handed = { i = p.i, x = p.x, y = p.y, t = title, k = key, s = sk, o = os }
  local npcName = s and (s.type == "accept" or s.type == "turnin" or s.type == "buy") and s.npc ~= "?" and s.npc or nil
  if not npcName and key and key:sub(1, 1) == "c" then npcName = D:Name(key) end
  local ok, done = pcall(ea.SetTarget, ea, { source = "Questicus", i = p.i, wx = p.x, wy = p.y, title = title,
    key = key, npcName = npcName, icon = s and Q.Guide.StepIcon and Q.Guide.StepIcon(s) or nil,
    data = stepData(s, title), priority = 60, stay = true, quiet = true })
  if not (ok and done) then handed = nil end
end
function A.HandOff()
  if handed then
    local ea = A.EverArrow()
    if ea then pcall(ea.ClearTarget, ea, "Questicus") end
    handed = nil
  end
end

-- hand EverArrow what Questicus' route points at now
function A:Update()
  if not (Q.char and Q.char.surveyDone) then return end
  local ea = A.EverArrow()
  if not ea then return end
  local p, s = Q.Guide:Target()
  local body = corpse()
  if body then p, s = body, nil end
  A.lastStep = s
  local off = Q.CollectOnly and Q.CollectOnly()
  handTo(ea, (not off) and p or nil, (not body) and s or nil, body and L["Your corpse"] or shortText(s))
end
A.Refresh = A.Update
function A:Preview() end        -- (layout mode: EverArrow's own windows are moved in EverArrow's layout mode)

-- the target moves as you go (the nearest open spot of a kill / collect step): checked a few times a second
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  if acc < 0.2 then return end
  acc = 0
  A:Update()
end)
Q:On("QC_TARGET_CHANGED", function() A:Update() end)
Q:On("QC_PLAN_UPDATED", function() A:Update() end)

-- EverArrow's settings (the arrow, the heads up, the marker in the world, its layout mode)
function A.Settings()
  if SlashCmdList and SlashCmdList.EVERARROW then SlashCmdList.EVERARROW("") return true end
  Q:Print(L["EverArrow isn't loaded - Questicus needs it for the arrow (it comes with Questicus)."])
end
function Q:ToggleArrow() A.Settings() end
Q:Command("arrow", "EverArrow's settings (the arrow, heads up and the marker in the world)", function() A.Settings() end)

Q:On("QC_READY", function()
  if not A.EverArrow() then
    Q:Print(L["EverArrow isn't loaded - Questicus needs it for the arrow (it comes with Questicus)."])
  end
end)
