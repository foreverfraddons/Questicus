-- The big window's page "Endgame" (user 2026-12-26, design board 7): the goals on the left, first pick first; on the right your plan - what is
-- left of each - or today: the runs that serve most of your goals. What stands there: Endgame.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local EG = Q.End
local K = T.Kit
local floor, max, min = math.floor, math.max, math.min
local GREEN = { 0.25, 1, 0.35 }

local function icon(c, x, y, s, r)
  if r.item then
    local _, ic, _, there = K.ItemLook(r.item)
    if not there then HB.loading = true end
    c:Icon(x, y, s, ic or r.face, true)
  else c:Icon(x, y, s, r.face or r.icon, not r.flat and true or nil) end
end
local function after(fn) return function() fn(); EG.Forget(); HB.Soon() end end

local function planView(c, x, y, w, st)
  if not EG.On() then
    local _, h = c:Text(x, y + 6, w, L["Pick something on the left: attunements, Dungeon Set 2, gear ... as many as you like."], 13, "dim", { wrap = true })
    return y + h + 14
  end
  for _, k in ipairs(EG.List()) do
    local rows, left = EG.Rows(k), 0
    for _, r in ipairs(rows) do if not r.done then left = left + 1 end end
    c:Text(x, y + 2, w * 0.7, L[EG.BY[k].title], 15, "gold")
    c:Text(x + w, y + 4, w * 0.3, #rows > 0 and left == 0 and L["done"] or "", 12, GREEN, { right = true })
    y = y + 26
    if rows.loading then HB.loading = true end
    local open = st.open == k
    local n, hidden = 0, 0
    for _, r in ipairs(rows) do
      -- (what is left first of all; the rest when you ask for it)
      if not open and (r.more or r.done or n >= 5) then hidden = hidden + 1
      else
        n = n + 1
        local on = r.done
        c:Card(x, y, w, 46, { fn = r.page and function() r.page() end or nil, line = on and GREEN or nil, tip = { r.title, r.note or false, r.page and L["Click: more about it"] or false } })
        icon(c, x + 9, y + 9, 28, r)
        local bw = 0
        if on then c:Icon(x + w - 30, y + 14, 18, "Interface\\RaidFrame\\ReadyCheck-Ready"); bw = 26
        elseif r.go then bw = c:Button(x + w - 9, y + 11, 0, 24, r.word, after(r.go), { right = true }) + 6 end
        local pw = not on and r.part and 52 or 0
        if pw > 0 then c:Text(x + w - bw - 14, y + 17, pw, r.part, 12, "dim", { right = true }) end
        local tw = w - 48 - bw - pw - 22
        c:Text(x + 48, y + 7, tw, r.title, 13, on and "dim" or "text")
        c:Text(x + 48, y + 25, tw, not on and r.note and (r.quest and L("Next: %s", r.note) or r.sub .. ", " .. r.note) or r.sub or "", 12, "dim")
        y = y + 50
      end
    end
    if #rows == 0 then c:Text(x, y, w, L["Nothing here right now."], 12, "dim"); y = y + 22 end
    if hidden > 0 or open then
      c:Button(x, y + 1, 0, 22, open and L["Show less"] or L("Show all %d", #rows), function() st.open = not open and k or nil; HB.Refresh() end)
      y = y + 28
    end
    y = y + 10
  end
  return y
end
local function todayView(c, x, y, w)
  local _, h = c:Text(x, y, w, L["One evening can move several of your goals. The best match for all of them stands on top."], 12, "dim", { wrap = true })
  y = y + h + 10
  local l = EG.On() and EG.Today() or {}
  if l.loading then HB.loading = true end
  if #l == 0 then c:Text(x, y, w, EG.On() and L["Nothing here right now."] or L["Pick what you want to work on"], 13, "dim"); return y + 24 end
  for i = 1, min(8, #l) do
    local e = l[i]
    local big = i == 1
    local ch = big and 62 or 50
    c:Card(x, y, w, ch, { sel = big, fn = e.page and function() e.page() end or nil, tip = { e.title, EG.Why(e), e.page and L["Click: more about it"] or false } })
    icon(c, x + 11, y + floor((ch - 30) / 2), 30, e)
    local bw = e.go and c:Button(x + w - 10, y + floor((ch - 26) / 2), 0, 26, e.word, after(e.go), { right = true, sel = big }) or 0
    -- (how many of your goals)
    local gx = x + w - bw - 22
    c:Text(gx, y + floor(ch / 2) - 6, 60, e.n > 1 and L("%d goals", e.n) or "", 12, "accent", { right = true })
    local tw = gx - 64 - (x + 52)
    c:Text(x + 52, y + (big and 13 or 8), tw, e.title, big and 15 or 13, big and "gold" or "text")
    c:Text(x + 52, y + (big and 35 or 27), tw, EG.Why(e), 12, "dim")
    y = y + ch + 5
  end
  return y
end

HB.Page({ key = "end", order = 1.1, title = "Endgame", icon = "Interface\\Icons\\INV_Misc_Note_02", when = function() return (Q.player.level or 1) >= EG.LEAST end, enter = function(tab)
  local st = HB.St("end")
  if tab then st.tab = tab end
  st.open = nil
end, draw = function(c, w)
  local st = HB.St("end")
  local lv = Q.player.level or 1
  local y = c:Head(L["Endgame"], lv >= 60 and L["Pick as many as you like, first pick first. Change it any time."] or L["Pick what you want to begin before 60. Their quests join your route."], w - 220)
  -- (nothing picked yet: the plan says so)
  local tab = st.tab or "plan"
  local function go(t) return function() st.tab = t; HB.canvasTop(); HB.Refresh() end end
  c:Tabs(w, 0, { { L["Your plan"], go("plan"), tab == "plan" }, { L["Today"], go("today"), tab == "today" } })
  local lw = 246
  local yy = y
  for _, g in ipairs(EG.GOALS) do
    local k = g[1]
    local at = EG.Has(k)
    c:Card(0, yy, lw, 50, { sel = at ~= nil, fn = function() EG.Set(k, not at); HB.Refresh() end, tip = { L[g[2]], L[g[3]], at and L["Click: leave it out"] or L["Click: work on it"] } })
    c:Icon(10, yy + 10, 30, g[4], true)
    c:Text(50, yy + 9, lw - 86, L[g[2]], 13, at and "gold" or "text")
    c:Text(50, yy + 27, lw - 60, L[g[3]], 12, "dim")
    if at then
      c:Icon(lw - 32, yy + 7, 20, Q.MEDIA .. "disc", nil, { color = T.c.gold })
      c:Text(lw - 37, yy + 11, 30, tostring(at), 12, { 0.08, 0.06, 0.04 }, { center = true })
    end
    yy = yy + 54
  end
  local x = lw + 16
  local by = tab == "today" and todayView(c, x, y, w - x) or planView(c, x, y, w - x, st)
  return max(yy, by) + 4
end })
Q:On("QC_GOALS", function() if HB.Shown() then HB.Soon() end end)
Q:Command("endgame", "your endgame plan: attunements, Dungeon Set 2, gear, raids", function() if (Q.player.level or 1) >= EG.LEAST then HB.Show("end") else Q:Print(L("From level %d on.", EG.LEAST)) end end)
