-- Your own waypoints: /way, a list of /way lines pasted in one go, and Ctrl-click on the minimap.
-- Questicus only reads them: each one is handed to EverArrow (EverArrow:SetTarget, source "Questicus /way",
-- priority 90 - above the route's 58, under your own map pin's 100), which leads you there with its arrow,
-- line, marker and map pin. (The trips Questicus' own buttons start come through here, too: those step back for EyeKneed - Arrow.lua, A.Trip.)
-- When EverArrow says you arrived, the next one of a list; then the route again.
local Q = Questicus
local L = Q.L
local T, D = Q.T, Q.Data
local WY = {}
Q.Way = WY
local cfg = function() return Q.db.beacon end

-- ------------------------------------------------------------------ zone names
local names
local function norm(s) return (s or ""):lower():gsub("[%s%p]", "") end
local function addMap(id)
  local info = C_Map.GetMapInfo and C_Map.GetMapInfo(id)
  if info and info.name and info.name ~= "" then
    local k = norm(info.name)
    -- (the zone wins over a dungeon map or floor of the same name)
    if not names[k] or (info.mapType == 3 and names[k].t ~= 3) then names[k] = { id = id, t = info.mapType } end
  end
end
local function buildNames()
  names = {}
  if not (C_Map and C_Map.GetMapChildrenInfo) then return end
  for _, root in ipairs({ 946, 947, 1414, 1415, 1945 }) do
    local ok, kids = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
    if ok and kids then for _, k in ipairs(kids) do addMap(k.mapID) end end
    addMap(root)
  end
end
function WY.MapByName(s)
  if not names then buildNames() end
  local k = norm(s)
  if k == "" then return end
  if names[k] then return names[k].id end
  -- the start of a name ("stv" won't do, "stranglethorn" will)
  local best
  for n, e in pairs(names) do
    if n:sub(1, #k) == k and (not best or #n < #best[1]) then best = { n, e.id } end
  end
  return best and best[2]
end

-- ------------------------------------------------------------------ /way
-- /way [zone | #mapID] x y [name]   (x y as 45.2 61.3 or 45.2, 61.3)
function WY.Parse(msg)
  msg = (msg or ""):gsub("^%s*/way%s*", ""):gsub(",", " ")
  local words = {}
  for w in msg:gmatch("%S+") do words[#words + 1] = w end
  -- the first two numbers next to each other are the coordinates
  local xi
  for i = 1, #words - 1 do
    if tonumber(words[i]) and tonumber(words[i + 1]) then xi = i; break end
  end
  if not xi then return end
  local x, y = tonumber(words[xi]), tonumber(words[xi + 1])
  if x > 1 or y > 1 then x, y = x / 100, y / 100 end
  if x < 0 or x > 1 or y < 0 or y > 1 then return end
  local zone = table.concat(words, " ", 1, xi - 1)
  local name = table.concat(words, " ", xi + 2)
  local m
  if zone:match("^#%d+$") then m = tonumber(zone:sub(2))
  elseif zone ~= "" then m = WY.MapByName(zone) end
  if zone ~= "" and not m then return nil, L("No zone called \"%s\"", zone) end
  if not m then
    -- the map you have open, else where you are
    m = (WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID())
      or (C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
  end
  if not m then return end
  return { m = m, x = x, y = y, name = name ~= "" and name or nil }
end

local SOURCE = "Questicus /way"
WY.SOURCE = SOURCE
WY.queue = {}                   -- the rest of a pasted list
WY.cur = nil                    -- { m, x, y, title } the one EverArrow leads to now
local function ea() return Q.Arrow and Q.Arrow.EverArrow and Q.Arrow.EverArrow() end
local function labelOf(w)
  if w.name then return w.name end
  local info = C_Map.GetMapInfo and C_Map.GetMapInfo(w.m)
  return ("%s %.1f, %.1f"):format(info and info.name or "", w.x * 100, w.y * 100)
end
local function lead(w, quiet)
  local e = ea()
  if not e then
    Q:Print(L["EverArrow isn't loaded - Questicus needs it for the arrow (it comes with Questicus)."])
    return false
  end
  local label = labelOf(w)
  -- (one EverArrow has finished goes first: it keeps a target it reached as "done", and a next one at the same
  -- place with the same name would count as that one again - a list of two identical lines stalled. One still
  -- being led stays: replacing it doesn't make EverArrow lead the route in between)
  local okT, tg = false, nil
  if type(rawget(e, "Targets")) == "function" then okT, tg = pcall(e.Targets, e) end
  local old = okT and type(tg) == "table" and tg[SOURCE]
  if type(old) == "table" and (old.done or old.priority ~= 90) then pcall(e.ClearTarget, e, SOURCE, true) end
  local t = { source = SOURCE, map = w.m, x = w.x, y = w.y, title = label, priority = 90 }
  local ok, done, why
  if w.trip then ok, done, why = Q.Arrow.Trip(e, t, w.auto, w.who)
  else Q.Arrow.NoTrip(SOURCE); ok, done, why = pcall(e.SetTarget, e, t) end
  if not (ok and done) then
    WY.cur = nil
    Q:Print(L["Can't put a waypoint there."] .. ((ok and type(why) == "string") and (" (" .. why .. ")") or ""))
    return false
  end
  WY.cur = { m = w.m, x = w.x, y = w.y, title = label }
  if not quiet then Q:Print(L("Waypoint: %s", label)) end
  return true
end
WY.Lead = lead
-- the next one of a list, else back to the route (EverArrow leads Questicus' step again)
function WY.Next()
  local n = table.remove(WY.queue, 1)
  if n and lead(n, true) then return true end
  if n then return WY.Next() end
  WY.cur = nil
  local e = ea()
  if e then pcall(e.ClearTarget, e, SOURCE) end
  return false
end
function WY.Clear()
  WY.queue = {}
  WY.Next()
end

function WY.Command(msg)
  local m = (msg or ""):lower():match("^%s*(%S*)")
  if m == "clear" or m == "reset" then
    WY.Clear()
    Q:Print(L["Your waypoints cleared - back to the route."])
    return
  end
  if m == "paste" then WY.ShowPaste(); return end
  if m == "" or m == "help" then
    Q:Print(L["/way [zone] x y [name] - a waypoint (zone: the open map or where you are when left out)"])
    Q:Print(L["/way paste - put in a list of /way lines, followed one after the other"])
    Q:Print(L["/way clear - drop your waypoints, back to the route"])
    Q:Print(L["Ctrl-click the minimap: a waypoint where you clicked"])
    return
  end
  local w, err = WY.Parse(msg)
  if not w then Q:Print(err or L["Use: /way [zone] x y [name]"]); return end
  WY.queue = {}
  lead(w)
end

-- several lines: the first now, the rest one after the other
function WY.Many(text)
  local list = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    local w = WY.Parse(line)
    if w then list[#list + 1] = w end
  end
  if #list == 0 then Q:Print(L["No /way lines in that."]); return 0 end
  WY.queue = {}
  for k = 2, #list do WY.queue[#WY.queue + 1] = list[k] end
  if not lead(list[1], true) then WY.queue = {}; return 0 end
  Q:Print(#list == 1 and L["1 waypoint - followed one after the other."] or L("%d waypoints - followed one after the other.", #list))
  return #list
end

-- EverArrow tells when you got there: the next one of the list. (Stopped by hand, it stays EverArrow's
-- "stopped" target - /everarrow resume leads there again, the list goes on from it; /way clear drops it.)
local hooked
local function hook()
  local e = ea()
  if hooked or not (e and type(rawget(e, "RegisterCallback")) == "function") then return end
  hooked = true
  pcall(e.RegisterCallback, e, "ARRIVED", function(t)
    local cur = WY.cur
    if not (cur and type(t) == "table" and t.source == SOURCE) then return end
    Q:Print(L("Reached %s.", t.title or L["your waypoint"]))
    -- (after EverArrow is done with its own stop; only if no new /way came in meanwhile)
    Q.After(0, function() if WY.cur == cur then WY.Next() end end)
  end)
end
Q:On("QC_READY", hook)

-- the paste window
local paste
function WY.ShowPaste()
  if not paste then
    paste = T.Window("QuesticusWayPaste", 420, 300, "Paste /way lines", nil)
    paste:SetFrameStrata("DIALOG")
    local sf = CreateFrame("ScrollFrame", nil, paste, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 14, -40)
    sf:SetPoint("BOTTOMRIGHT", -34, 48)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(true)
    eb:SetFont(T.FONT, 12, "")
    eb:SetWidth(360)
    eb:SetScript("OnEscapePressed", function() paste:Hide() end)
    sf:SetScrollChild(eb)
    paste.eb = eb
    local go = T.Button(paste, L["Follow these"], 120, 24)
    go:SetPoint("BOTTOMRIGHT", -14, 12)
    go:SetScript("OnClick", function() if WY.Many(eb:GetText()) > 0 then paste:Hide() end end)
    local cancel = T.Button(paste, L["Cancel"], 90, 24)
    cancel:SetPoint("RIGHT", go, "LEFT", -8, 0)
    cancel:SetScript("OnClick", function() paste:Hide() end)
  end
  paste.eb:SetText("")
  paste:Show()
  paste.eb:SetFocus()
end

-- a window with text to copy (Ctrl+C); typing doesn't change it
local shown
function WY.ShowText(title, text)
  if not shown then
    shown = T.Window("QuesticusCopyText", 520, 340, "", nil)
    shown:SetFrameStrata("DIALOG")
    local sf = CreateFrame("ScrollFrame", nil, shown, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 14, -34)
    sf:SetPoint("BOTTOMRIGHT", -34, 14)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(true)
    eb:SetFont(T.FONT, 11, "")
    eb:SetWidth(460)
    eb:SetScript("OnEscapePressed", function() shown:Hide() end)
    eb:SetScript("OnTextChanged", function(self, user)
      if user then self:SetText(shown.text or ""); self:HighlightText() end
    end)
    sf:SetScrollChild(eb)
    shown.eb = eb
  end
  shown.text = text
  shown.title:SetText(title)
  shown.eb:SetText(text)
  shown:Show()
  shown.eb:SetFocus()
  shown.eb:HighlightText()
end

SLASH_QUESTICUSWAY1 = "/qway"
-- (/way too, unless another addon - TomTom - has it)
if not (SlashCmdList.TOMTOM_WAY or (_G.TomTom)) then SLASH_QUESTICUSWAY2 = "/way" end
SlashCmdList.QUESTICUSWAY = WY.Command
Q:Command("way", "a waypoint: /qc way [zone] x y [name], /qc way paste, /qc way clear", function(rest) WY.Command(rest) end)

-- ------------------------------------------------------------------ Ctrl-click the minimap
-- the spot under the cursor on the minimap, in world yards
function WY.MinimapCursorPos()
  local here = D:PlayerPos()
  if not (here and Minimap) then return end
  local cx, cy = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  local mx, my = Minimap:GetCenter()
  local ex, ny = cx / s - mx, cy / s - my
  local zoom = Minimap:GetZoom() or 0
  local MS = Q.Pins and Q.Pins.MINIMAP_SIZE      -- (Pins.lua's table: it was read here as a global that doesn't exist)
  local sizes = (IsIndoors and IsIndoors() and MS and MS.indoor) or (MS and MS.outdoor) or {}
  local radius = (sizes[zoom] or 466) / 2
  local scale = (Minimap:GetWidth() / 2) / radius
  ex, ny = ex / scale, ny / scale
  if GetCVar and GetCVar("rotateMinimap") == "1" then
    local f = GetPlayerFacing and GetPlayerFacing() or 0         -- (counts to the left, from north)
    local c, sn = math.cos(f), math.sin(f)
    ex, ny = ex * c - ny * sn, ex * sn + ny * c
  end
  -- (east on screen is minus "y" - world y grows to the west)
  return { i = here.i, x = here.x + ny, y = here.y - ex }
end
local function onMinimapClick(_, button)
  if button ~= "LeftButton" or not (IsControlKeyDown and IsControlKeyDown()) then return end
  if cfg().minimapPins == false then return end
  local pt = WY.MinimapCursorPos()
  if not pt then return end
  local m, x, y = D:MapPos(pt)
  if not m then Q:Print(L["Can't put a waypoint there."]); return end
  WY.queue = {}
  lead({ m = m, x = x, y = y })
end
Q:On("QC_READY", function()
  if Minimap and Minimap.HookScript then Minimap:HookScript("OnMouseUp", onMinimapClick) end
end)
