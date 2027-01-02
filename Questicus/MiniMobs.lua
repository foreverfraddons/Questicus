-- The minimap: where quest mobs are, as you want it (all the spots, the nearest few, a soft patch, nothing), and your group over every icon of ours.
-- (a player, 2027-01-01, with 22 skulls on his minimap: "I dont need to know every possible spawn of my quest objective, not on the minimap anyway ...
-- I cant find my wifes marker and the herb im trying to get"; user: "Add both into one setting, also allow resizing of the each type of icon",
-- "group members should show above all questicus icons anyways")
local Q = Questicus
local D, PN = Q.Data, Q.Pins
local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt
local MB = {}
Q.MiniMobs = MB

-- ------------------------------------------------------------------ the setting
MB.MODES = { "all", "few", "area", "none" }
MB.FEW = 5
local OK = {}
for _, m in ipairs(MB.MODES) do OK[m] = true end
function MB.Mode() local m = Q.db.pins.mmMobs; return OK[m] and m or "few" end
function MB.SetMode(m) Q.db.pins.mmMobs = OK[m] and m or nil; PN.MinimapDirty() end
function MB.Strength() return Q.db.pins.mmArea == "light" and "light" or "medium" end
function MB.SetStrength(v) Q.db.pins.mmArea = v == "light" and "light" or nil; PN.MinimapDirty() end

-- ------------------------------------------------------------------ the patch
local WIDE = 110                     -- yards: a mob wanders about, and stands somewhere near its spot
local RED = { 0.93, 0.31, 0.20 }
local MOST = 70
local STRONG = { light = 0.26, medium = 0.46 }
local patch, mask, shape
local blobs, used = {}, 0
local function square() return GetMinimapShape and GetMinimapShape() == "SQUARE" or false end
local function layer()
  if not patch then
    patch = CreateFrame("Frame", nil, Minimap)
    patch:SetAllPoints(Minimap)
    if patch.SetClipsChildren then patch:SetClipsChildren(true) end
    mask = patch.CreateMaskTexture and patch:CreateMaskTexture() or nil
    if mask then mask:SetAllPoints(patch) end
  end
  patch:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 1)
  local sh = square() and "sq" or "round"
  if mask and sh ~= shape then
    shape = sh
    mask:SetTexture(sh == "sq" and "Interface\\Buttons\\WHITE8X8" or Q.MEDIA .. "disc", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  end
  return patch
end
local function blob(x, y, d, a)
  used = used + 1
  local t = blobs[used]
  if not t then
    t = patch:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(Q.MEDIA .. "glow")
    if mask and t.AddMaskTexture then t:AddMaskTexture(mask) end
    blobs[used] = t
  end
  t:SetVertexColor(RED[1], RED[2], RED[3], a)
  t:SetSize(d, d)
  t:ClearAllPoints()
  t:SetPoint("CENTER", patch, "CENTER", x, y)
  t:Show()
end
function MB.NoArea()
  for i = 1, used do blobs[i]:Hide() end
  used = 0
end
MB.Blobs = function() return used, blobs, patch end
-- the spots near you, for the nearest few and the patch: [1] of the mobs of your step, [2] of your other quests' (the same tables every time: this runs
-- 4 times a second while you walk)
local near = { {}, {} }
local made, count, from, within = { {}, {} }, { 0, 0 }, nil, 0
function MB.Begin(here, reach)
  from, within = here, reach
  count[1], count[2] = 0, 0
end
function MB.Near(k, p, npc, title)
  local dx, dy = p.x - from.x, p.y - from.y
  local d = dx * dx + dy * dy
  if d > within * within then return end
  local n = count[k] + 1
  count[k] = n
  local e = made[k][n]
  if not e then e = {}; made[k][n] = e end
  e.p, e.npc, e.title, e.d, e.n = p, npc, title, sqrt(d), n
  near[k][n] = e
end
local function trim() for k = 1, 2 do local l = near[k]; for i = count[k] + 1, #l do l[i] = nil end end end

-- spots that stand close together are one blob, a stronger one. The places they are put together by are the world's, not the minimap's: the patch
-- lies still while you walk. raw(x, y) -> where that is on the minimap; scale: pixels a yard
local SHARE = { 1, 0.5 }
local cells, pots, seen = {}, {}, {}
local function byFar(a, b) if a.far ~= b.far then return a.far < b.far end return a.px < b.px end
function MB.Area(raw, scale)
  layer()
  MB.NoArea()
  trim()
  local w = Minimap:GetWidth() or 140
  local d = max(w * 0.2, min(w * 0.4, WIDE * scale))
  local cell = d * 0.35 / scale
  wipe(cells); wipe(seen)
  local nc = 0
  for k = 1, 2 do
    for _, e in ipairs(near[k]) do
      local p = e.p
      local id = floor(p.x / cell) * 100003 + floor(p.y / cell)
      local c = cells[id]
      if not c then
        nc = nc + 1
        c = pots[nc]
        if not c then c = {}; pots[nc] = c end
        c.n, c.x, c.y, c.a = 0, 0, 0, 0
        cells[id] = c
      end
      c.n, c.x, c.y, c.a = c.n + 1, c.x + p.x, c.y + p.y, max(c.a, SHARE[k])
    end
  end
  local reach = w / 2 + d / 2
  local sq = square()
  for i = 1, nc do
    local c = pots[i]
    local x, y = raw(c.x / c.n, c.y / c.n)
    local far = sq and max(math.abs(x), math.abs(y)) or sqrt(x * x + y * y)
    if far < reach then c.px, c.py, c.far = x, y, far; seen[#seen + 1] = c end
  end
  table.sort(seen, byFar)
  local strong = STRONG[MB.Strength()]
  for i = 1, min(#seen, MOST) do
    local c = seen[i]
    blob(c.px, c.py, d, strong * c.a * min(1, 0.55 + 0.15 * c.n))
  end
end

-- the nearest spots, of the mobs of your step first; put(entry, of your step) -> true when it found room. One that is shown keeps its place until
-- another one is clearly closer: no swapping to and fro
local STAY = 10
local was, is = {}, {}
local function byNear(a, b) if a.d ~= b.d then return a.d < b.d end return a.n < b.n end
function MB.Few(put)
  trim()
  local n = 0
  wipe(is)
  for k = 1, 2 do
    local l = near[k]
    if n < MB.FEW and #l > 0 then
      for _, e in ipairs(l) do if was[e.p] then e.d = e.d - STAY end end
      table.sort(l, byNear)
      for _, e in ipairs(l) do
        if n >= MB.FEW then break end
        if put(e, k == 1) then n = n + 1; is[e.p] = true end
      end
    end
  end
  was, is = is, was
  return n
end

-- ------------------------------------------------------------------ your group
-- The game paints its group dots into the minimap itself: every frame on the minimap is over them, ours too. So a dot of our own stands right on each of
-- them, over every icon of ours. Where the game tells nobody's place (a dungeon), there is none.
local over
local dots = {}
local SIZE = 11
function MB.GroupSize() local v = tonumber(Q.db.pins.mmGroup); return v and max(0.6, min(2, v)) or 1 end
function MB.SetGroupSize(v) Q.db.pins.mmGroup = v ~= 1 and v or nil end
local function dot(i)
  local f = dots[i]
  if not f then
    f = over:CreateTexture(nil, "OVERLAY", nil, 1)
    f.back = over:CreateTexture(nil, "OVERLAY", nil, 0)
    f.back:SetTexture(Q.MEDIA .. "dot")
    f.back:SetVertexColor(0, 0, 0, 0.85)
    f.back:SetPoint("CENTER", f, "CENTER")
    local a = "WhiteCircle-RaidBlips"
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(a) and f.SetAtlas then f:SetAtlas(a) else f:SetTexture(Q.MEDIA .. "dot") end
    dots[i] = f
  end
  local s = SIZE * MB.GroupSize()
  if f.size ~= s then f.size = s; f:SetSize(s, s); f.back:SetSize(s + 3, s + 3) end
  return f
end
local function off(from) for i = from, #dots do local f = dots[i]; if f.on then f.on = false; f:Hide(); f.back:Hide() end end end
function MB.Dots() return dots, over end
local function color(u)
  local _, c = UnitClass(u)
  if c == nil or Q.Secret(c) then return 1, 1, 1 end
  local k = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[c]
  if k then return k.r, k.g, k.b end
  return 1, 1, 1
end
local UNITS = { party = {}, raid = {} }
for i = 1, 4 do UNITS.party[i] = "party" .. i end
for i = 1, 40 do UNITS.raid[i] = "raid" .. i end
-- xy(spot) -> x, y on the minimap, nil outside of it
function MB.Group(here, xy)
  if not here or not (IsInGroup and IsInGroup()) or type(UnitPosition) ~= "function" then off(1) return 0 end
  if not over then
    over = CreateFrame("Frame", nil, Minimap)
    over:SetAllPoints(Minimap)
    if over.EnableMouse then over:EnableMouse(false) end
  end
  over:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 40)
  local raid = IsInRaid and IsInRaid() or false
  local list = raid and UNITS.raid or UNITS.party
  local n, spot = 0, MB.spot or {}
  MB.spot = spot
  for i = 1, raid and min(40, GetNumGroupMembers and GetNumGroupMembers() or 0) or 4 do
    local u = list[i]
    local me = raid and UnitIsUnit(u, "player")
    if Q.Secret(me) then me = true end
    if UnitExists(u) and not me then
      local ok, x, y, _, inst = pcall(UnitPosition, u)
      if ok and x ~= nil and not (Q.Secret(x) or Q.Secret(y) or Q.Secret(inst)) and inst == here.i then
        spot.i, spot.x, spot.y = inst, x, y
        local px, py = xy(spot)
        if px then
          n = n + 1
          local f = dot(n)
          if not f.on or f.px ~= px or f.py ~= py then
            f:ClearAllPoints()
            f:SetPoint("CENTER", Minimap, "CENTER", px, py)
            f.px, f.py = px, py
          end
          f:SetVertexColor(color(u))
          if not f.on then f.on = true; f:Show(); f.back:Show() end
        end
      end
    end
  end
  off(n + 1)
  return n
end
function MB.NoGroup() off(1) end
