-- Character > Talents (the design TalentMix, user 2026-12-30: "yes build that I like it"): the trees with a build in them, the road there level by level,
-- your next point with a reason and a button, and builds brought in or shared. What is behind it: Talents.lua, the builds: TalentData.lua.
local Q = Questicus
local L = Q.L
local HB, TL = Q.Hub, Q.Talents
local T = Q.T
local floor, max, min = math.floor, math.max, math.min
local GREEN, RED = { 0.5, 0.83, 0.54 }, { 1, 0.54, 0.44 }
local TP = {}
Q.TalentPage = TP
local MODES = { { "road", "Leveling" }, { "raid", "Raids and dungeons" }, { "pvp", "PvP" } }
local NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
local function className(k)
  local n = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[k]
  return type(n) == "string" and n or L[NAMES[k]]
end
-- the tabs of the Character page, on both of its views
function TP.Tabs(c, w, st)
  local t = st.tab == "talents"
  return c:Tabs(w, 0, { { L["Gear"], function() st.tab = nil; HB.canvasTop(); HB.Refresh() end, not t }, { L["Talents"], function() st.tab = "talents"; HB.canvasTop(); HB.Refresh() end, t },
    { L["Gearing guide"], function() HB.Show("gear") end }, { L["Change spec"], function() Q.GearGuide.picking = true; HB.Refresh() end } })
end
function TP.Open(spec, mode)
  local st = HB.St("char")
  st.tab, st.tcls, st.tspec, st.tmode, st.tlv, st.tsel, st.task, st.toff = "talents", Q.player.class, spec, mode, nil, nil, nil, 0
  HB.Show("char")
end
-- one after the other of the same talent: { key, from, to, rank after it, n }
function TP.Runs(road)
  local o = {}
  for i, e in ipairs(road) do
    local l = o[#o]
    if l and l.key == e.key then l.to, l.rank, l.n = e.level, e.rank, l.n + 1 else o[#o + 1] = { key = e.key, from = e.level, to = e.level, rank = e.rank, n = 1, i = i } end
  end
  return o
end
-- a row of buttons, on to the next line where it gets too long; returns the y under it
local function buttons(c, x, y, w, list)
  local at = x
  for _, b in ipairs(list) do
    local bw = c:Button(at, y, 0, 22, b[1], b[2], { sel = b[3], tip = b[4] })
    if at > x and at + bw > x + w then
      -- (asked its width by drawing it: once more, on the next line)
      c.n.button = c.n.button - 1
      at, y = x, y + 26
      bw = c:Button(at, y, 0, 22, b[1], b[2], { sel = b[3], tip = b[4] })
    end
    at = at + bw + 5
  end
  return y + 28
end

local CELL, STEP = 34, 54
function TP.Draw(c, w, st)
  c:Text(0, 2, w * 0.4, L["Talents"], 18, "accent")
  TP.Tabs(c, w, st)
  local me = Q.player.class
  local class = st.tcls or me
  local function set(fn) return function() st.tsel, st.task, st.tsaid = nil, nil, nil; fn(); HB.Refresh() end end
  local y = 34
  local l = {}
  for _, k in ipairs(TL.CLASSES) do l[#l + 1] = { className(k), set(function() st.tcls, st.tspec, st.tmode, st.tlv, st.toff = k, nil, nil, nil, 0 end), k == class } end
  y = buttons(c, 0, y, w, l)
  local tr = TL.Tree(class)
  if not tr then
    local _, h = c:Text(0, y + 8, w, L["The talents of WoW: Forever come with ForeverDB, and yours is too old for them. Update ForeverDB, then this page fills itself."], 13, "text", { wrap = true })
    return y + h + 24
  end
  -- the spec, and what for
  local builds = TL.Builds(class)
  local spec, mode = st.tspec, st.tmode
  if not builds[spec] then
    if class == me then local s, m = TL.Followed(); spec = s; if mode == nil then mode = m end end
    if not builds[spec] then spec = TL.Spec(TL.Specs(class)[1][1]) end
  end
  local own = TL.Own(class)
  if type(mode) == "number" and not TL.Build(class, spec, mode) then mode = nil end
  mode = mode or "road"
  local b = TL.Build(class, spec, mode)
  if not b then mode = "road"; b = TL.Build(class, spec, mode) end
  l = {}
  local seen = {}
  for _, s in ipairs(TL.Specs(class)) do
    local k = TL.Spec(s[1])
    if builds[k] and not seen[k] then seen[k] = true; l[#l + 1] = { L[Q.Gear.RoleName(k, class)], set(function() st.tspec, st.tmode, st.toff = k, type(mode) == "string" and mode or "road", 0 end), k == spec and not b.own } end
  end
  local bx = w - c:Button(w, y, 0, 22, L["Share this build"], function() st.tbox = st.tbox ~= "out" and "out" or nil; HB.Refresh() end, { right = true, sel = st.tbox == "out" }) - 5
  bx = bx - c:Button(bx, y, 0, 22, L["Bring in a build"], function() st.tbox = st.tbox ~= "in" and "in" or nil; st.tsaid = nil; HB.Refresh() end, { right = true, sel = st.tbox == "in" })
  y = buttons(c, 0, y, bx - 8, l)
  l = {}
  for _, m in ipairs(MODES) do if builds[spec][m[1]] then l[#l + 1] = { L[m[2]], set(function() st.tspec, st.tmode, st.toff = spec, m[1], 0 end), mode == m[1] } end end
  for _, o in ipairs(own) do l[#l + 1] = { o.name, set(function() st.tspec, st.tmode, st.toff = spec, o.id, 0 end), mode == o.id, L["Your own build"] } end
  -- your points as they are, or a look ahead
  local level = Q.player.level or 1
  local now = class == me and TL.Now() or nil
  local road1 = mode == "road" or b.own or level >= 60 and now ~= nil
  local real = now and road1 and not st.tlv
  local lv = st.tlv or max(9, level)
  local r, road, lost, stray = nil, {}, {}, 0
  if not road1 then r = TL.Count(b.order)
  elseif real then r = now; road, lost = TL.Road(tr, b.order, r); stray = TL.Stray(b.order, r)
  else
    r = now and lv > level and now or {}
    local all = TL.Road(tr, b.order, r)
    local k = {}
    for a, n in pairs(r) do k[a] = n end
    for _, e in ipairs(all) do if e.level <= lv then k[e.key] = (k[e.key] or 0) + 1 else road[#road + 1] = e end end
    r = k
  end
  local lx = w
  if road1 then
    c:Text(w, y + 4, 26, tostring(lv), 13, "gold", { right = true })
    c:Range(w - 190, y + 1, 158, 9, 60, function() return st.tlv or max(9, level) end, function(v)
      v = floor(v + 0.5)
      if v ~= (st.tlv or max(9, level)) then st.tlv, st.tsel, st.task = v ~= level and v or not now and v or nil, nil, nil; HB.Soon() end
    end)
    c:Text(w - 198, y + 4, 90, real and L["Your level"] or L["At level"], 12, "dim", { right = true })
    lx = w - 290
    if now and st.tlv then lx = lx - c:Button(lx, y, 0, 22, L["Back to your points"], set(function() st.tlv = nil end), { right = true }) - 8 end
  end
  y = buttons(c, 0, y, lx, l)
  -- bring in, share
  if st.tbox == "in" then
    local got, bad = TL.Read(st.ttext)
    c:Text(13, y + 10, w * 0.6, L["Paste a Wowhead link or a Questicus code"], 12, "dim"); c:Text(w - 316, y + 10, 150, L["Name it"], 12, "dim")
    c:Input(12, y + 27, w - 340, 24, st.ttext or "", function(v) st.ttext = v; HB.Refresh() end, { max = 400, hint = "https://www.wowhead.com/forever/talent-calc/..." })
    c:Input(w - 318, y + 27, 140, 24, st.tname or "", function(v) st.tname = v; HB.Refresh() end, { max = 24, hint = L["My build"] })
    c:Button(w - 12, y + 27, 154, 24, L["Use this build"], function()
      local g, why = TL.Read(st.ttext)
      if not g then st.tsaid = why; HB.Refresh() return end
      local i, full = TL.Keep(g, st.tname)
      if not i then st.tsaid = full; HB.Refresh() return end
      st.tcls, st.tspec, st.tmode, st.tlv, st.tbox, st.ttext, st.tname, st.tsel, st.toff, st.tsaid = g.class, g.class == class and spec or nil, i, nil, nil, nil, nil, nil, 0, nil
      HB.Refresh()
    end, { right = true, sel = got ~= nil, dim = not got })
    local words = st.tsaid or bad
    if got and not st.tsaid then
      local s = TL.Sums(TL.Count(got.order))
      words = className(got.class) .. ", " .. table.concat(s, " / ") .. ", " .. (got.given and L("%d points, with their order.", #got.order) or L("%d points without an order: Questicus works one out.", #got.order))
    end
    c:Text(13, y + 58, w - 26, words, 12, got and not st.tsaid and GREEN or (st.ttext or "") ~= "" and RED or "dim")
    c:Card(0, y, w, 80, { under = true, line = "accent" })
    y = y + 90
  elseif st.tbox == "out" then
    local code, link = TL.Code(class, b.order), TL.Link(class, b.order)
    local h2 = floor((w - 36) / 2)
    local tip = { L["Click into the field, then Ctrl+C."] }
    c:Text(13, y + 10, h2, L["For another Questicus player"], 12, "dim"); c:Text(24 + h2, y + 10, h2, L["Wowhead link, for everyone else"], 12, "dim")
    c:Input(12, y + 27, h2, 24, code, function() HB.Refresh() end, { max = 400, tip = tip }); c:Input(24 + h2, y + 27, h2, 24, link, function() HB.Refresh() end, { max = 400, tip = tip })
    c:Text(13, y + 58, w - 26, tip[1], 12, "dim")
    c:Card(0, y, w, 80, { under = true, line = "accent" })
    y = y + 90
  end

  -- ---------------------------------------------------------------- the trees
  local lw = 246
  local tx = lw + 12
  local tw = floor((w - tx - 16) / 3)
  local ends = TL.Count(b.order)
  local first = {}
  for _, e in ipairs(road) do if not first[e.key] then first[e.key] = e.level end end
  local nextKey = road[1] and road[1].key
  local cur = st.tsel and tr.by[st.tsel] and st.tsel or nextKey
  local sums = TL.Sums(r)
  local loading = false
  for i, t in ipairs(tr) do
    local x0 = tx + (i - 1) * (tw + 8)
    local col = floor((tw - 14) / 4)
    c:Card(x0, y, tw, 34 + 7 * STEP, { under = true, line = sums[i] == max(sums[1], sums[2], sums[3]) and sums[i] > 0 and "accent" or nil })
    c:Text(x0 + 10, y + 9, tw - 50, TL.TreeName(t), 13, "accent"); c:Text(x0 + tw - 10, y + 9, 40, tostring(sums[i]), 13, "text", { right = true })
    local function spot(e) return x0 + 7 + e.col * col + floor((col - CELL) / 2), y + 33 + e.row * STEP end
    for _, e in ipairs(t.list) do
      local p = e.pre and tr.by[e.pre]
      if p then
        local ax, ay = spot(p)
        local ex, ey = spot(e)
        local on = (r[e.pre] or 0) >= p.max
        local k = on and "gold" or "dim"
        if ex ~= ax then c:Rect(min(ax, ex) + (p.row == e.row and CELL or CELL / 2), ey + CELL / 2, math.abs(ex - ax) - (p.row == e.row and CELL or CELL / 2), 2, k, on and 0.9 or 0.5) end
        if ey > ay then c:Rect(ax + CELL / 2 - 1, ay + CELL + 17, 2, ey - ay - CELL - 18 + (ex ~= ax and CELL / 2 or 0), k, on and 0.9 or 0.5) end
      end
    end
    for _, e in ipairs(t.list) do
      local x, yy = spot(e)
      local have, plan = r[e.key] or 0, first[e.key] or ends[e.key]
      local nm, icon, spell = TL.Look(e, max(1, have))
      if nm == "..." then loading = true end
      local isNext, sel = e.key == nextKey, e.key == st.tsel
      local line = sel and { 1, 1, 1 } or isNext and "accent" or have >= e.max and "gold" or have > 0 and GREEN or plan and { 0.55, 0.42, 0.32 } or "line"
      c:Icon(x, yy, CELL, icon, line, { grey = have == 0, alpha = have > 0 and 1 or plan and 0.8 or 0.35 })
      c:Card(x - 2, yy - 2, CELL + 4, CELL + 18, { flat = true, fn = function() st.tsel = st.tsel ~= e.key and e.key or nil; st.task = nil; HB.Refresh() end,
        over = function() if spell then pcall(function() GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR"); GameTooltip:SetSpellByID(spell); GameTooltip:Show() end) end end })
      -- (under the picture, never on it: when the first point of it comes, and how many are in)
      local at, col2 = first[e.key], have >= e.max and "gold" or have > 0 and GREEN or plan and "text" or "dim"
      if at then
        c:Round(x - 2, yy + CELL + 3, 17, 13, isNext and "accent" or { 0.5, 0.38, 0.29 }, 1); c:Text(x - 2, yy + CELL + 4, 17, tostring(at), 11, { 0.08, 0.07, 0.06 }, { center = true })
        c:Text(x + CELL + 3, yy + CELL + 4, 22, have .. "/" .. e.max, 11, col2, { right = true })
      else c:Text(x - 2, yy + CELL + 4, CELL + 4, have .. "/" .. e.max, 11, col2, { center = true, alpha = (have > 0 or plan) and 1 or 0.5 }) end
    end
  end
  if loading then HB.loading = true end
  local th = 34 + 7 * STEP

  -- ---------------------------------------------------------------- your point
  local e = cur and tr.by[cur]
  local free = real and TL.Free() or 0
  local ly = y + 11
  local picked = st.tsel and tr.by[st.tsel]
  local head = picked and L["The talent you clicked"] or nextKey and (free > 1 and L("%d points to spend", free) or free == 1 and L["Your point to spend"] or L("Your point at level %d", road[1].level)) or road1 and L["Finished"] or L["The whole build"]
  c:Text(12, ly, lw - 24, head, 12, "accent")
  if e then
    local have = r[cur] or 0
    local show = min(e.max, picked and max(1, have) or (nextKey and have + 1 or e.max))
    local nm, icon = TL.Look(e, show)
    c:Icon(12, ly + 20, 34, icon, "accent"); c:Text(54, ly + 21, lw - 66, nm, 14, "gold")
    c:Text(54, ly + 39, lw - 66, TL.TreeName(tr[e.tree]) .. ", " .. L("%d of %d points", have, e.max), 12, "dim")
    ly = ly + 62
    local words = TL.Words(e, show)
    if words then local _, h = c:Text(12, ly, lw - 24, words, 12, "text", { wrap = true, lines = 6 }); ly = ly + min(h, 96) + 5 end
    local why = mode == "road" and TL.Why(class, spec, cur)
    if why and (ends[cur] or 0) > 0 then local _, h = c:Text(12, ly, lw - 24, Q.Color(T.HEX.accent, L["Why:"]) .. " " .. why, 12, "text", { wrap = true, lines = 3 }); ly = ly + h + 5 end
  else local _, h = c:Text(12, ly + 19, lw - 24, L["Click a talent to see what it does."], 12, "text", { wrap = true }); ly = ly + 19 + h + 5 end
  if real and nextKey and not picked and free > 0 then
    local keys = {}
    local function put(n, x, bw, words)
      local k = {}
      for i = 1, min(n, #road) do k[i] = road[i].key end
      local sig = table.concat(k)
      c:Button(x, ly, bw, 26, st.task == sig and L["Yes, put it in"] or words, function()
        local at = GetTime and GetTime() or 0
        if st.task ~= sig then
          st.task, st.taskAt, st.tsaid = sig, at, nil
          Q.After(12, function() if st.task == sig and st.taskAt == at then st.task = nil; HB.Soon() end end)
          HB.Refresh() return
        end
        -- (a double click is one answer, not two)
        if at - (st.taskAt or 0) < 0.6 then return end
        local got, no = TL.Take(k)
        st.task, st.tsaid = nil, not got and no or nil
        HB.Refresh()
      end, { sel = true })
    end
    local n = min(free, #road)
    if n > 1 then local half = floor((lw - 30) / 2); put(1, 12, half, L["Only this one"]); put(n, 18 + half, half, L("All %d points", n)) else put(1, 12, lw - 24, L["Take this point"]) end
    ly = ly + 32
    if st.task then local _, h = c:Text(12, ly, lw - 24, L["Undoing it costs gold at your class trainer."], 12, RED, { wrap = true }); ly = ly + h + 5 end
  end
  if st.tsaid and st.tbox ~= "in" then local _, h = c:Text(12, ly, lw - 24, st.tsaid, 12, RED, { wrap = true }); ly = ly + h + 5 end
  if stray > 0 and real then
    local _, h = c:Text(12, ly, lw - 24, L("%d of your points are not in this build. They stay, the plan goes on with the rest.", stray), 12, "dim", { wrap = true })
    ly = ly + h + 5
    c:Button(12, ly, 0, 22, L["Lead me to the trainer"], function() Q.Places.ClassTrainer() end, { tip = L["Your class trainer takes your points back for gold."] })
    ly = ly + 28
  end
  ly = ly + 4
  c:Card(0, y, lw, ly - y, { under = true, line = "accent" })

  -- ---------------------------------------------------------------- the road
  ly = ly + 9
  c:Text(2, ly, lw, road1 and L["Level by level"] or L["What is in it"], 13, "accent")
  ly = ly + 20
  local runs
  if road1 then runs = TP.Runs(road)
  else
    local o = {}
    local n = {}
    for i, k in ipairs(b.order) do n[k] = (n[k] or 0) + 1; o[i] = { key = k, level = 0, rank = n[k] } end
    runs = TP.Runs(o)
  end
  local RH = 27
  local fit = max(6, floor((y + th - ly) / RH))
  local top = max(0, min(#runs - fit, st.toff or 0))
  local function off(v) st.toff = max(0, min(#runs - fit, v)); HB.Refresh() end
  local rw = #runs > fit and lw - 12 or lw
  for i = 1, min(fit, #runs - top) do
    local u = runs[top + i]
    local x = tr.by[u.key]
    local ry = ly + (i - 1) * RH
    local nm, icon = TL.Look(x, u.rank)
    local big = x.max == 1 or x.row >= 5
    c:Card(0, ry, rw, RH - 4, { sel = st.tsel == u.key, line = road1 and top + i == 1 and "accent" or nil, fn = function() st.tsel = st.tsel ~= u.key and u.key or nil; st.task = nil; HB.Refresh() end })
    local at = 6
    if road1 then c:Text(42, ry + 5, 40, u.from == u.to and tostring(u.from) or u.from .. "-" .. u.to, 12, top + i == 1 and "gold" or "dim", { right = true }); at = 48 end
    c:Icon(at, ry + 3, 17, icon, true)
    local pw = 52
    c:Text(at + 24, ry + 5, rw - at - 24 - pw - 6, nm, 12, big and "gold" or "text")
    c:Text(rw - 7, ry + 5, pw, x.max == 1 and L["new"] or L("%d of %d", u.rank, x.max), 12, big and "gold" or "dim", { right = true })
  end
  if #runs == 0 then c:Text(2, ly + 2, lw, L["Every point of it is spent."], 12, "dim") end
  if #runs > fit then c:Slide(lw - 4, ly, fit * RH - 4, #runs, fit, top, off); c:Wheel(0, ly, lw, fit * RH, function(v) off(top - v * 2) end) end
  ly = ly + max(1, min(fit, #runs)) * RH + 6

  -- ---------------------------------------------------------------- what kind of build it is
  local fy = y + th + 10
  local fx = w
  if b.own then
    fx = fx - c:Button(w, fy, 0, 22, st.tdel == mode and L["Yes, take it out"] or L["Take this build out"], function()
      if st.tdel ~= mode then st.tdel = mode; HB.Refresh() return end
      TL.Drop(class, mode); st.tmode, st.tdel, st.tsel, st.task = "road", nil, nil, nil; HB.Refresh()
    end, { right = true, dim = true }) - 6
  else st.tdel = nil end
  if class == me then
    local s, m, chosen = TL.Followed()
    local on = m == mode and (b.own or s == spec)
    if on then
      if chosen then fx = fx - c:Button(fx, fy, 0, 22, L["You follow this build"], set(function() TL.Follow(nil) end), { right = true, sel = true, tip = { L["You follow this build"], L["Click: back to the one that fits your spec."] } }) - 6
      else c:Text(fx, fy + 4, 200, L["You follow this build"], 12, GREEN, { right = true }); fx = fx - 206 end
    else fx = fx - c:Button(fx, fy, 0, 22, L["Follow this build"], set(function() TL.Follow(spec, mode) end), { right = true, tip = { L["Follow this build"], L["The window after a level asks for the points of this one."] } }) - 6 end
  end
  local words = b.old and Q.Color(T.HEX.bad, L["The game's talents have changed since this build was made: look twice before you take a point."]) .. " " .. b.why or b.why
  if real and #lost > 0 and #road > 0 and level < 60 or real and #lost > 0 and stray > 0 then
    local n = {}
    for i, q in ipairs(lost) do if i > 4 then n[#n + 1] = L("and %d more", #lost - 4) break end n[#n + 1] = (TL.Look(tr.by[q[1]], 1)) end
    words = words .. " " .. L("No points left for: %s.", table.concat(n, ", "))
  end
  local _, h = c:Text(tx, fy + 4, max(120, fx - tx - 8), words, 12, "dim", { wrap = true })
  fy = fy + max(28, h + 10)
  -- the window after a level
  c:Switch(tx, fy + 4, Q.prefs.talentAsk ~= false, function() Q.prefs.talentAsk = Q.prefs.talentAsk == false; HB.Refresh() end)
  c:Text(tx + 42, fy + 5, w - tx - 42, L["After a level, a small window asks whether to put the point in"], 12, "text")
  return max(ly, fy + 30)
end
Q:On("QC_TALENTS", function() if HB.Shown("char") and HB.St("char").tab == "talents" then HB.Soon(0.1) end end)
