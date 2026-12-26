-- Windows that slide (user 2026-12-26: "Add slide out animation for route planner when being tucked/untucked and when you press a button thats
-- opens a page have slide out anchored to the route planner, you can unanchor it after the first time by simply moving it, visually show the
-- anchor being broken/being anchored ... animate it still coming out and going in the route planner to its respective button, regardless of
-- where it is on the screen").
-- What flies is a light panel with the page's icon; the window itself is there at once and shows when the panel has landed: nothing waits for
-- the picture, and text isn't drawn anew at every size.
-- Q.db.hub.slide = false: nothing flies; Q.db.hub.dock = false: the big window stands where you put it (nil = attached to the guide);
-- Q.db.hub.dockSide = the side you put it on.
local Q = Questicus
local T = Q.T
local SL = {}
Q.Slide = SL
local max, min, abs = math.max, math.min, math.abs
local GAP = 12                           -- between the guide and the window attached to it: the link is seen there
local REACH_X, REACH_Y = 45, 60          -- so far you can pull it before the link breaks
local OUT, BACK, FADE = 0.24, 0.2, 0.1   -- seconds

local function cfg() return Q.Hub.Cfg() end
local function quiet() return cfg().slide == false or Q.Layout and Q.Layout.Active and Q.Layout:Active() or false end
local function num(v) if type(v) ~= "number" or Q.Secret(v) or v ~= v then return nil end return v end
local function screen() return num(UIParent:GetWidth()) or 1600, num(UIParent:GetHeight()) or 900 end
-- where a frame is, in the screen's units: { l, t, w, h } (t = its top, from below); nil: nowhere
function SL.Rect(f)
  if not f or not f.GetLeft then return nil end
  local l, r, t, b = num(f:GetLeft()), num(f:GetRight()), num(f:GetTop()), num(f:GetBottom())
  if not (l and r and t and b) then return nil end
  local k = (num(f:GetEffectiveScale()) or 1) / (num(UIParent:GetEffectiveScale()) or 1)
  return { l = l * k, t = t * k, w = (r - l) * k, h = (t - b) * k }
end
local rect = SL.Rect
local function size(f) return (num(f:GetEffectiveScale()) or 1) / (num(UIParent:GetEffectiveScale()) or 1) end
local function ease(p) p = 1 - p; return 1 - p * p * p end
local function mix(a, b, p) return a + (b - a) * p end

-- ------------------------------------------------------------------ what moves now: { step(seconds) -> true while it goes on }
local jobs, clock = {}, nil
local function report(e)
  Q:Debug("slide: " .. tostring(e))
  if geterrorhandler then geterrorhandler()(e) end
end
local function run(key, step)
  jobs[key] = step
  if not clock then
    clock = CreateFrame("Frame", nil, UIParent)
    clock:SetScript("OnUpdate", function(s, el)
      -- (a slow frame isn't half the way)
      el = min(el or 0, 0.05)
      local now = {}
      for k, fn in pairs(jobs) do now[#now + 1] = { k, fn } end
      for _, j in ipairs(now) do
        -- (one may have ended or started another)
        if jobs[j[1]] == j[2] then
          local ok, on = pcall(j[2], el)
          if (not ok or not on) and jobs[j[1]] == j[2] then jobs[j[1]] = nil end
          -- (never a window left see-through, or half on its way)
          if not ok then SL.Broke(j[1]); report(on) end
        end
      end
      if next(jobs) == nil then s:Hide() end
    end)
  end
  clock:Show()
end

-- ------------------------------------------------------------------ the panel that flies
local ghosts = {}
local function ghost(key)
  local g = ghosts[key]
  if g then return g end
  g = CreateFrame("Frame", nil, UIParent)
  g:SetFrameStrata("HIGH")
  local bg = T.RFill(g, T.c.bg, 6)
  T.Skin(bg, T.c.bg)
  T.Border(g, T.c.accent, 6)
  g.icon = g:CreateTexture(nil, "ARTWORK")
  g:Hide()
  g.on, g.shows, g.at = false, false, false
  ghosts[key] = g
  return g
end
local function lay(g, r)
  g.at = r
  g:ClearAllPoints()
  g:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", r.l, r.t)
  g:SetSize(max(4, r.w), max(4, r.h))
  local s = max(10, min(40, min(r.w, r.h) - 6))
  g.icon:SetSize(s, s)
  g.icon:ClearAllPoints(); g.icon:SetPoint("CENTER")
end
-- stops a flight: the window it brought is seen
function SL.Land(key)
  local g = ghosts[key]
  if not g or not g.on then return end
  g.on = false
  g:Hide()
  jobs["fly" .. key] = nil
  if g.shows then g.shows:SetAlpha(1); g.shows = false end
end
-- from a place to a place (or a function: a place that moves); shows = the frame that stands there then (nil: the panel vanishes into it). One that is still under way turns round
local function fly(key, from, to, icon, shows, dur)
  if quiet() or not from or not to then SL.Land(key) return false end
  local g = ghost(key)
  if g.on then from = g.at end
  SL.Land(key)
  g.on, g.shows = true, shows or false
  T.Pic(g.icon, icon or (Q.MEDIA .. "i_questicus"), 32, true)
  -- (a click on the way must not land on a window you can't see yet)
  g:EnableMouse(shows ~= nil and not dur)
  g:SetAlpha(1)
  lay(g, from)
  g:Show()
  if shows then shows:SetAlpha(0) end
  local t = 0
  dur = dur or shows and OUT or BACK
  run("fly" .. key, function(el)
    if not g.on then return false end
    t = t + el
    local p = min(1, t / dur)
    local e = shows and ease(p) or p * p
    local to = type(to) == "function" and to() or type(to) == "table" and to or g.at
    lay(g, { l = mix(from.l, to.l, e), t = mix(from.t, to.t, e), w = mix(from.w, to.w, e), h = mix(from.h, to.h, e) })
    if not shows then g:SetAlpha(1 - 0.6 * p); if p < 1 then return true end
    elseif t < dur + FADE then
      local f = max(0, (t - dur) / FADE)
      g:SetAlpha(1 - f); shows:SetAlpha(f)
      return true
    end
    SL.Land(key)
    return false
  end)
  return true
end
SL.Fly = fly
function SL.Broke(key)
  local g = key:match("^fly(.+)")
  if g then SL.Land(g) elseif key == "drag" then SL.drag = nil elseif key == "glide" then SL.Place(Q.Hub.Frame()) end
end

-- ------------------------------------------------------------------ the guide: away and back
-- the small thing that stands for it, when there is one on the screen
local function chip()
  local c = Q.Tuck and Q.Tuck.Spot and Q.Tuck.Spot()
  return c and c:IsVisible() and c or nil
end
-- it became another thing while it is in your hand: from one shape to the other, wherever that is by then
function SL.Morph(c, from) fly("guide", from, function() return rect(c) end, Q.MEDIA .. "icon", c, 0.14) end
local function guide()
  local g = Q.Guide and Q.Guide.Frame and Q.Guide.Frame()
  return g and g:IsVisible() and g or nil
end
function SL.Tucked(from)
  local c = chip()
  SL.Unlink()
  SL.home, SL.side = nil, nil
  if c then fly("guide", from, rect(c), Q.MEDIA .. "icon", c) end
end
function SL.Untucked(from)
  local g = guide()
  -- (the small thing is seen again next time)
  if g then fly("guide", from, rect(g), Q.MEDIA .. "icon", g) end
  SL.Follow(true)
end

-- ------------------------------------------------------------------ the big window: out of its button, and back into it
-- the button of a page; no bar there: the guide's edge, or the small thing; nil: nothing of the guide is on the screen
function SL.Button(key)
  local r = Q.Hub.rail
  if r and r:IsVisible() then
    for _, b in ipairs(r.b or {}) do if b.key == key and b:IsShown() then return rect(b), b end end
  end
  local g = guide()
  local q = g and rect(g)
  if q then return { l = q.l + q.w / 2 - 14, t = q.t - 8, w = 28, h = 28 } end
  local c = chip()
  return c and rect(c) or nil
end
function SL.Opened(win, key)
  local p = Q.Hub.BY[key]
  fly("hub", SL.Button(key), rect(win), p and p.icon, win)
end
function SL.Closed(win, key)
  local at = rect(win)
  local p = Q.Hub.BY[key]
  SL.waits = nil
  SL.Unlink()
  local d = SL.drag
  if d then
    SL.drag, jobs.drag = nil, nil
    -- (closed with it in your hand: that's its place)
    if not d.on and not d.loose then
      local spot = SL.Spot(win)
      if spot then cfg().at, cfg().dock = spot, false end
    end
  end
  if jobs.glide then jobs.glide = nil; SL.Place(win) end
  if not UIParent:IsVisible() then SL.Land("hub") return end
  fly("hub", at, SL.Button(key), p and p.icon, nil)
end

-- ------------------------------------------------------------------ attached to the guide
function SL.Docked() return cfg().dock ~= false end
-- what it is attached to: the guide, or what stands for it; what of it is outermost on a side (the side bar)
local function home() return guide() or chip() end
local function outer(h, side)
  local r = Q.Hub.rail
  if h == guide() and r and r:IsVisible() and Q.Hub.Bar() == "beside" and Q.Hub.RailSide() == side then return r end
  return h
end
-- its place on that side: { l, t, w, h, side }, and how much of the window has no room there
-- a tab that lies at the top or bottom of the screen: the window goes under it, or over it
local UP = { up = true, down = true }
local function sides(h)
  if h.hang == "top" then return { "down" } elseif h.hang == "bottom" then return { "up" } end
  return { "left", "right" }
end
local function slot(win, h, side)
  local H, N, W = rect(h), rect(outer(h, side)), rect(win)
  local k = size(win)
  local w, hh = W and W.w or Q.Hub.W * k, W and W.h or Q.Hub.H * k
  if not H or not N then return nil end
  local sw, sh = screen()
  if UP[side] then
    local want = side == "down" and H.t - H.h - GAP or H.t + GAP + hh
    local t = max(min(hh, sh), min(sh, want))
    return { l = max(0, min(sw - w, H.l + H.w / 2 - w / 2)), t = t, w = w, h = hh, side = side }, abs(t - want)
  end
  local want = side == "right" and N.l + N.w + GAP or N.l - GAP - w
  local l = max(0, min(sw - w, want))
  return { l = l, t = max(min(hh, sh), min(sh, H.t)), w = w, h = hh, side = side }, abs(l - want)
end
-- the side for it: where you put it, else where the buttons are, else where there is more room
local function choose(win, h)
  local only = sides(h)
  if not only[2] then return (slot(win, h, only[1])) end
  local pick = cfg().dockSide
  local first = pick or Q.Hub.Bar() == "beside" and Q.Hub.RailSide() or nil
  local a, x = slot(win, h, "left")
  local b, y = slot(win, h, "right")
  if not a or not b then return nil end
  if first == "left" and x < 1 then return a end
  if first == "right" and y < 1 then return b end
  if abs(x - y) < 1 then return first == "left" and a or b end
  return x < y and a or b
end
-- a place on the screen, held by nothing (units of the screen)
local function put(win, l, t)
  local k = size(win)
  win:ClearAllPoints()
  win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l / k, t / k)
end
-- where it stands, as it is saved: { point, x, y }
function SL.Spot(win)
  local at = rect(win)
  if not at then return nil end
  local k, _, sh = size(win), screen()
  return { "TOPLEFT", at.l / k, (at.t - sh) / k }
end
-- fixed to the guide: it goes along when the guide is moved
local function fix(win, h, s)
  local H, k = rect(h), size(win)
  win:ClearAllPoints()
  -- (a frame that hangs on the window itself can't hold it: never a window without a place)
  if not pcall(win.SetPoint, win, "TOPLEFT", h, "TOPLEFT", (s.l - H.l) / k, (s.t - H.t) / k) then put(win, s.l, s.t) end
  local other = SL.side ~= s.side
  SL.side, SL.home, SL.waits = s.side, h, nil
  -- (the shopping list stands on the far side)
  if other and Q.Hub.PlaceList then Q.Hub.PlaceList() end
end
local function free(win, at)
  T.PlaceAt(win, at)
  SL.side, SL.home = nil, nil
end
-- before it opens
function SL.Place(win)
  SL.Wire(win)
  SL.WireGuide()
  local h = SL.Docked() and home()
  local s = h and choose(win, h)
  if s then fix(win, h, s); SL.Link(win) else free(win, cfg().at); SL.Unlink() end
end
-- on, but nowhere on the screen (it lost its place): back beside the guide, or in the middle
function SL.Guard(win)
  if not win:IsShown() or not win.GetRect or win:GetRect() ~= nil then return end
  SL.drag, jobs.drag, jobs.glide = nil, nil, nil
  SL.Place(win)
  if win:GetRect() == nil then free(win); SL.Unlink() end
end
-- what held it is gone from the screen (another small thing stands for the guide now, or none): no link to nothing
function SL.Check()
  local h = SL.home
  if not UIParent:IsVisible() then return end
  local c = not guide() and chip()
  if c and (SL.waits or h == c) then
    -- (the small thing is there and still: beside it again after a drag that was cut short, or after one of them changed its size)
    local win = Q.Hub.Frame()
    if not win or not win:IsShown() or not SL.Docked() or SL.drag or jobs.glide or c.dragging == true or c.moving == true then return end
    if SL.waits then SL.Moved() return end
    local s = sides(c)[2] and not UP[SL.side] and slot(win, c, SL.side) or choose(win, c)
    local at = rect(win)
    if s and at and (abs(at.l - s.l) > 1 or abs(at.t - s.t) > 1 or UP[s.side]) then fix(win, c, s); SL.Link(win) end
    return
  end
  if not h or h:IsVisible() then return end
  SL.home, SL.side = nil, nil
  SL.Unlink()
  local win = Q.Hub.Frame()
  if win and win:IsShown() and SL.Docked() and not SL.drag and not guide() and chip() then jobs.glide = nil; SL.Place(win) end
end
if UIParent and UIParent.HookScript then UIParent:HookScript("OnShow", function() Q.After(0.1, function()
  SL.Check(); SL.Follow()
  local win = Q.Hub.Frame()
  if win and win:IsShown() and SL.home and not SL.drag and not jobs.glide then SL.Link(win) end
end) end) end
-- the guide moved, grew, came back: along with it; anew = the side may change
function SL.Follow(anew)
  SL.WireGuide()
  local win = Q.Hub.Frame()
  if not win or not win:IsShown() or SL.drag or jobs.glide or not SL.Docked() then return end
  local h = guide()
  if not h then SL.Check() return end
  local s = not anew and SL.side and slot(win, h, SL.side) or choose(win, h)
  local at = rect(win)
  if not s or not at then return end
  if SL.home == h and SL.side == s.side and abs(at.l - s.l) < 1 and abs(at.t - s.t) < 1 then SL.Link(win) return end
  -- (a new place after you let go of the guide: it slides there)
  if anew and not quiet() and (abs(at.l - s.l) > 4 or abs(at.t - s.t) > 4) then SL.Glide(win, h, s) else fix(win, h, s); SL.Link(win) end
end
-- the small thing that stands for the guide is in your hand: the window waits where it is ...
function SL.Let()
  local win = Q.Hub.Frame()
  if not win or not win:IsShown() then return end
  -- (also when it was still on its way there)
  local at = (jobs.glide or SL.home and SL.home == chip()) and rect(win)
  if not at then return end
  jobs.glide, SL.waits = nil, true
  put(win, at.l, at.t)
  SL.home, SL.side = nil, nil
  SL.Unlink()
end
-- ... and goes to it when you let go
function SL.Moved()
  local win = Q.Hub.Frame()
  if not win or not win:IsShown() or SL.drag or not SL.Docked() or guide() then return end
  local h = chip()
  local s, at = h and choose(win, h), rect(win)
  if not s or not at then return end
  if abs(at.l - s.l) > 4 or abs(at.t - s.t) > 4 then SL.Glide(win, h, s) else fix(win, h, s); SL.Link(win) end
end
function SL.Glide(win, h, s, done)
  local from = rect(win)
  local function there()
    fix(win, h, s)
    if done then done() else SL.Link(win) end
  end
  if quiet() or not from then there() return end
  -- (still flying out: it lands where it was going to be put)
  SL.Land("hub")
  SL.Unlink()
  local t = 0
  run("glide", function(el)
    t = t + el
    local e = ease(min(1, t / 0.18))
    put(win, mix(from.l, s.l, e), mix(from.t, s.t, e))
    if t < 0.18 then return true end
    jobs.glide = nil
    there()
    return false
  end)
end

-- ------------------------------------------------------------------ the link between them
local link
local ROWS = { 40, 62 }                  -- so far under the top
local function lines(parent, n)
  local l = parent:CreateLine(nil, "ARTWORK", nil, n)
  l:SetColorTexture(1, 1, 1, 1)
  return l
end
-- (part of the window: in front of and behind other windows like it, and seen when it is)
local function build(win)
  link = CreateFrame("Frame", nil, win)
  link:SetFrameLevel((win:GetFrameLevel() or 1) + 40)
  link:SetAllPoints(win)
  link:EnableMouse(false)
  link.row, link.mid = {}, false
  for i = 1, #ROWS do
    local r = { a = lines(link, 2), b = lines(link, 2), da = lines(link, 1), db = lines(link, 1), knob = {} }
    for j = 1, 2 do
      local d = link:CreateTexture(nil, "OVERLAY")
      d:SetSize(8, 8); d:SetTexture(Q.MEDIA .. "disc")
      r.knob[j] = d
    end
    link.row[i] = r
  end
  link.flash = link:CreateTexture(nil, "OVERLAY")
  link.flash:SetTexture(Q.MEDIA .. "glow")
  link.flash:Hide()
  -- where it will be put when you let go
  link.hint = CreateFrame("Frame", nil, UIParent)
  link.hint:SetFrameStrata("LOW")
  link.hint:EnableMouse(false)
  link.hint.fill = T.RFill(link.hint, { 1, 1, 1, 0.06 }, 8)
  T.Border(link.hint, T.c.accent, 8, 2)
  link.hint:Hide()
  link:Hide()
end
function SL.Unlink()
  jobs.join, jobs.snap = nil, nil
  if link then link:Hide(); link.hint:Hide(); link.flash:Hide() end
end
-- the two ends of a row, in the screen's units: at the guide, at the window; nil: there is no gap to bridge
local function ends(win, h, side, down)
  local N, W, H = rect(outer(h, side)), rect(win), rect(h)
  if not (N and W and H) then return nil end
  if UP[side] then
    local x = max(W.l + 20, min(W.l + W.w - 20, H.l + H.w / 2)) + down - 51
    local y1, y2 = side == "down" and H.t - H.h or H.t, side == "down" and W.t or W.t - W.h
    return { x, y1 }, { x, y2 }, (y1 - y2) * (side == "down" and 1 or -1)
  end
  local x1 = side == "right" and N.l + N.w or N.l
  local x2 = side == "right" and W.l or W.l + W.w
  return { x1, H.t - min(down, max(8, H.h - 10)) }, { x2, W.t - down }, (x2 - x1) * (side == "right" and 1 or -1)
end
local function draw(l, a, b, thick, c, alpha)
  local k = size(link)
  l:SetThickness(thick)
  l:SetStartPoint("BOTTOMLEFT", UIParent, a[1] / k, a[2] / k)
  l:SetEndPoint("BOTTOMLEFT", UIParent, b[1] / k, b[2] / k)
  l:SetVertexColor(c[1], c[2], c[3], alpha)
  l:Show()
end
local DARK = { 0, 0, 0 }
-- p = how much of the way from both ends is there (1 = joined), pull = 0 .. 1 how hard it is pulled
local function paint(win, h, side, p, pull, alpha)
  if not link then build(win) end
  local a, b = T.c.accent, T.c.bad
  local c = { mix(a[1], b[1], pull), mix(a[2], b[2], pull), mix(a[3], b[3], pull) }
  local thick = 4 - 2.2 * pull
  local any
  for i, down in ipairs(ROWS) do
    local r = link.row[i]
    local from, to, gap = ends(win, h, side, down)
    local on = from ~= nil and gap > 3
    if on then
      any = true
      local m1 = { mix(from[1], to[1], p / 2), mix(from[2], to[2], p / 2) }
      local m2 = { mix(to[1], from[1], p / 2), mix(to[2], from[2], p / 2) }
      draw(r.da, from, m1, thick + 3, DARK, alpha * 0.8); draw(r.db, to, m2, thick + 3, DARK, alpha * 0.8)
      draw(r.a, from, m1, thick, c, alpha); draw(r.b, to, m2, thick, c, alpha)
      for j, e in ipairs({ from, to }) do
        local d = r.knob[j]
        d:ClearAllPoints(); d:SetPoint("CENTER", UIParent, "BOTTOMLEFT", e[1] / size(link), e[2] / size(link))
        d:SetVertexColor(c[1], c[2], c[3], alpha); d:Show()
      end
      local off = (ROWS[2] - ROWS[1]) / 2
      if i == 1 then link.mid = { (from[1] + to[1]) / 2 + (UP[side] and off or 0), (from[2] + to[2]) / 2 - (UP[side] and 0 or off) } end
    else for _, l in ipairs({ r.a, r.b, r.da, r.db, r.knob[1], r.knob[2] }) do l:Hide() end end
  end
  link:SetShown(any == true)
  return any == true
end
-- joined, at rest: fixed to both frames, so it goes along when the guide is dragged
function SL.Link(win)
  local h, side = SL.home, SL.side
  if not (h and side and h:IsVisible()) or jobs.join then return end
  jobs.snap = nil
  if not paint(win, h, side, 1, 0, 1) then return end
  link.hint:Hide(); link.flash:Hide()
  -- (under or over a tab: that one only moves in your hand, and the link is drawn anew then)
  if UP[side] then return end
  local n = outer(h, side)
  local H, N = rect(h), rect(n)
  local k = side == "right" and { "TOPRIGHT", "TOPLEFT" } or { "TOPLEFT", "TOPRIGHT" }
  for i, down in ipairs(ROWS) do
    local r = link.row[i]
    local y1, y2 = (H.t - min(down, max(8, H.h - 10)) - N.t) / size(link), -down / size(link)
    -- (one line is enough now)
    r.b:Hide(); r.db:Hide()
    for _, l in ipairs({ r.a, r.da }) do l:SetStartPoint(k[1], n, 0, y1); l:SetEndPoint(k[2], win, 0, y2) end
    r.knob[1]:ClearAllPoints(); r.knob[1]:SetPoint("CENTER", n, k[1], 0, y1)
    r.knob[2]:ClearAllPoints(); r.knob[2]:SetPoint("CENTER", win, k[2], 0, y2)
  end
end
local function flash(c, wide)
  if quiet() or not (link and link.mid) then return end
  local f, m, t = link.flash, link.mid, 0
  link:Show()
  f:Show()
  run("flash", function(el)
    t = t + el
    local p = min(1, t / 0.35)
    local s = mix(16, wide, ease(p))
    f:SetSize(s, s); f:ClearAllPoints(); f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", m[1] / size(link), m[2] / size(link))
    f:SetVertexColor(c[1], c[2], c[3], 1 - p)
    if p < 1 then return true end
    f:Hide()
    return false
  end)
end
-- it snaps: both halves spring back
local function snap(win, h, side)
  jobs.join = nil
  link.hint:Hide()
  if quiet() then link:Hide() return end
  flash(T.c.bad, 90)
  local t = 0
  run("snap", function(el)
    t = t + el
    local p = min(1, t / 0.28)
    paint(win, h, side, (1 - ease(p)) * 0.8, 1, 1 - p * p)
    link:Show()
    if p < 1 then return true end
    if not jobs.flash or t > 0.4 then link:Hide() return false end
    return true
  end)
end
-- it joins: both halves reach for each other
local function join(win, h, side, after)
  jobs.snap = nil
  if quiet() then if after then after() end return end
  local t = 0
  run("join", function(el)
    t = t + el
    local p = min(1, t / 0.16)
    paint(win, h, side, ease(p), 0, 1)
    if p < 1 then return true end
    jobs.join = nil
    if after then after() end
    flash(T.c.good, 70)
    return false
  end)
end

-- ------------------------------------------------------------------ pulling it off, putting it back
-- the nearest side of the guide, and how far off (1 = the link breaks)
local function near(win, d)
  local h = home()
  local at = h and rect(win)
  if not at then return nil end
  local best, bd
  local own = choose(win, h)
  for _, side in ipairs(sides(h)) do
    local s, lack = slot(win, h, side)
    -- (a side the window doesn't fit on: only when it is there already, or fits nowhere better)
    if s and (lack < 1 or d and d.side == side or own and own.side == side) then
      local d = max(abs(at.l - s.l) / REACH_X, abs(at.t - s.t) / REACH_Y)
      if not bd or d < bd then best, bd = s, d end
    end
  end
  return best, bd, h
end
local function effects(win, d)
  local s, far, h = near(win, d)
  if not s then
    -- (the guide went away meanwhile)
    if d.on then d.on, d.loose = false, true; SL.Unlink() end
    return
  end
  if d.on and far >= 1 then
    d.on = false
    snap(win, d.h or h, d.side or s.side)
  elseif not d.on and far < 0.8 then
    d.on, d.loose, d.side, d.h = true, false, s.side, h
    join(win, h, s.side)
  elseif d.on then
    d.side, d.h = s.side, h
    if not jobs.join then paint(win, h, s.side, 1, min(1, far), 1) end
  end
  if link then
    local hint = link.hint
    hint:SetShown(d.on and far > 0.12)
    if d.on then hint:ClearAllPoints(); hint:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.l, s.t); hint:SetSize(s.w, s.h) end
  end
end
local function mouse()
  local k = num(UIParent:GetEffectiveScale()) or 1
  local x, y = GetCursorPosition()
  x, y = num(x), num(y)
  if x and y then return x / k, y / k end
end
-- The window is moved by us, not by StartMoving: that one lost the place of a window that is fixed to another frame (user 2026-12-26: "broke my
-- frame"; saved place empty). It hangs on the screen itself from the first moment you pull it.
local function carry(win, d)
  local x, y = mouse()
  if not x then return end
  local sw, sh = screen()
  local w, h = d.from.w, d.from.h
  put(win, max(min(0, sw - w), min(max(0, sw - w), d.from.l + x - d.x)), max(min(h, sh), min(max(h, sh), d.from.t + y - d.y)))
end
-- late: the button went up some time ago, the mouse is somewhere else by now
local function drop(win, late)
  local d = SL.drag
  if not d then return end
  SL.drag = nil
  jobs.drag = nil
  -- (where it is now decides, not the last picture)
  if not late then carry(win, d) end
  -- (the whole interface was hidden with it in your hand: still held, it goes back)
  if d.on and not UIParent:IsVisible() then
    local s = d.h and slot(win, d.h, d.side)
    if s then SL.Unlink(); fix(win, d.h, s) return end
  end
  local ok, s, far, h = pcall(near, win, d)
  if not ok then report(s); s, far, h = nil, nil, nil end
  if s and far and (d.on and far < 1 or far < 0.8) then
    -- (the place you had it at stays for the next time you pull it off)
    cfg().dock = nil
    if not UP[s.side] then cfg().dockSide = s.side end
    local was = d.on
    SL.Glide(win, h, s, function() if was then SL.Link(win); if link and link:IsShown() then flash(T.c.good, 70) end else join(win, h, s.side, function() SL.Link(win) end) end end)
  else
    local to = rect(win)
    local moved = to and max(abs(to.l - d.from.l) / REACH_X, abs(to.t - d.from.t) / REACH_Y) or 1
    -- (nudged while the guide was tucked away: attached all the same when that's back)
    if not (d.loose and h and moved < 1) then
      cfg().at = SL.Spot(win) or cfg().at
      if not d.loose or h then cfg().dock = false end
    end
    SL.side, SL.home = nil, nil
    if d.on and link then snap(win, d.h, d.side) elseif not jobs.snap then SL.Unlink() end
  end
  -- (the switch in the options says it)
  Q.Hub.Soon()
end
local function pulling(win)
  return function()
    local d = SL.drag
    if not d then return false end
    -- (let go, and nobody said so)
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
      d.up = (d.up or 0) + 1
      if d.up > 2 then drop(win, true) return false end
      return true
    end
    d.up = 0
    carry(win, d)
    -- (a picture that fails never keeps the window from following your hand)
    if not d.plain then
      local ok, e = pcall(effects, win, d)
      if not ok then d.plain = true; SL.Unlink(); report(e) end
    end
    return true
  end
end
function SL.Wire(win)
  if SL.wired == win or not win.bar then return end
  SL.wired = win
  win.bar:SetScript("OnDragStart", function()
    if cfg().locked or SL.drag then return end
    jobs.glide = nil
    SL.Land("hub")
    SL.Guard(win)
    local from = rect(win)
    local x, y = mouse()
    if not from or not x then return end
    -- loose: attached, but the guide isn't there to hold it now
    local on = SL.home ~= nil and SL.Docked()
    SL.drag = { on = on, loose = SL.Docked() and not on, side = SL.side, h = SL.home, from = from, x = x, y = y }
    put(win, from.l, from.t)
    run("drag", pulling(win))
  end)
  win.bar:SetScript("OnDragStop", function() drop(win) end)
end
-- the guide: moved, or gone from the screen (closed, tucked away, hidden by somebody): nothing holds the window then
function SL.WireGuide()
  local g = Q.Guide and Q.Guide.Frame and Q.Guide.Frame()
  if not g or SL.guide == g then return end
  SL.guide = g
  if g.bar then g.bar:HookScript("OnDragStop", function() SL.Follow(true) end) end
  g:HookScript("OnHide", function()
    -- (the whole interface is hidden: it comes back as it was)
    if SL.home ~= g or not UIParent:IsShown() or g:IsShown() then return end
    SL.home, SL.side = nil, nil
    if SL.drag then SL.drag.on, SL.drag.loose = false, true end
    if jobs.glide then jobs.glide = nil; local w = Q.Hub.Frame(); local at = rect(w); if at then put(w, at.l, at.t) end end
    SL.Unlink()
  end)
end
-- Options: attached or not
function SL.SetDock(v)
  if v then cfg().dock = nil else cfg().dock = false end
  local win = Q.Hub.Frame()
  if not (win and win:IsShown()) then return end
  if v then SL.Follow(true)
  else
    -- (it stays where it is)
    local at = SL.Spot(win)
    if at then cfg().at = at; free(win, at) end
    SL.Unlink()
  end
end
Q:On("QC_LOOK", function() SL.Follow() end)
