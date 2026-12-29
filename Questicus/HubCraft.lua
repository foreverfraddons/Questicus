-- "Workbench" on the Professions page (design CraftLists, user 2026-12-28: "Yes that, looks good"): your recipes and the ones you're missing on the
-- left, the one you picked in the middle - what it takes, or how to get it -, your lists on the right. "All lists" on top, or one profession at a
-- time. What it all takes and what a click makes is worked out in MyCraft.lua; nothing is bought without a question first.
local Q = Questicus
local L = Q.L
local T, D, PG, BT, PW, MC, HB = Q.T, Q.Data, Q.ProfGuide, Q.BuyTrip, Q.ProfWheel, Q.MyCraft, Q.Hub
local K = T.Kit
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local ICONS = "Interface\\Icons\\"
local PART = 40                          -- so many recipes of a group at once, "More" shows the next ones
local ORANGE, YELLOW, GREEN, GREY = { 1, 0.55, 0.27 }, { 1, 0.86, 0.25 }, { 0.32, 0.8, 0.32 }, { 0.64, 0.62, 0.6 }

function HB.CraftOn() return Q.char ~= nil and Q.char.profMine == true and #MC.Lines() > 0 end
-- the two ways the page goes: buttons for its head
function HB.CraftTabs(list)
  if #MC.Lines() == 0 then return list end
  local on = HB.CraftOn()
  list[#list + 1] = { L["Guide me"], function() Q.char.profMine = nil; HB.canvasTop(); HB.Refresh() end, not on, L["Your way to 300, step by step."] }
  list[#list + 1] = { L["Workbench"], function() Q.char.profMine = true; HB.canvasTop(); HB.Refresh() end, on, L["You pick what to make, Questicus helps with the rest."] }
  return list
end

local function color(r, skill)
  if skill < (r.y or 0) then return ORANGE, 1 elseif skill < (r.g or 0) then return YELLOW, 2 elseif skill < (r.r or 0) then return GREEN, 3 end
  return GREY, 4
end
local function nameOf(spell) return PG.RecipeName(spell, MC.Rec(spell)) end
local function itemName(item) return D:Name("i" .. item) end
local function iconOf(spell)
  local r = MC.Rec(spell)
  if r.m then return PG.IconOf(r.m) end
  return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell) or ICONS .. "Trade_Engraving"
end
local function qualOf(r) local rec = r.m and D:Item(r.m); return K.Qual(rec and rec[2] or 1) end
local WAY = { make = "Make it", vendor = "Vendor", ah = "Auction house", farm = "Farm" }

-- ------------------------------------------------------------------ the state
local function state()
  local st = HB.St("craft")
  st.f, st.q, st.open, st.more = st.f or "all", st.q or "", st.open or {}, st.more or {}
  return st
end
-- the professions shown: one, or all of yours
local function scope(st, mine)
  if st.line then for _, p in ipairs(mine) do if p[1] == st.line then return { p[1] } end end st.line = nil end
  local out = {}
  for i, p in ipairs(mine) do out[i] = p[1] end
  return out
end
local function pick(st, spell, n)
  st.sel, st.n = spell, n or max(1, min(20, PG.Known(spell) and MC.Can(spell) or 1))
  HB.canvasTop()
  HB.Refresh()
end
function HB.CraftOpen(line) local st = state(); st.line = line; st.sel = nil end

-- ------------------------------------------------------------------ the head: all lists, or one
local function head(top, pw, st, mine)
  local x0 = top:Tabs(pw, 0, HB.CraftTabs({}))
  top:Text(0, 2, x0 - 10, L["Professions"], 18, "accent")
  local n = #mine + 1
  local w = min(150, floor((pw - 6 * (n - 1)) / n))
  local lists = 0
  for _, p in ipairs(mine) do if #MC.List(p[1]) > 0 then lists = lists + 1 end end
  local x = 0
  local function chip(name, right, sub, on, lit, fn, tip)
    top:Card(x, 36, w, 44, { sel = on, fn = fn, tip = tip })
    top:Text(x + 9, 43, w - (right and 44 or 16), name, 12, on and "gold" or "text")
    if right then top:Text(x + w - 8, 43, 34, right, 12, "dim", { right = true }) end
    top:Text(x + 9, 60, w - 16, sub, 11, lit and "accent" or "dim")
    x = x + w + 6
  end
  chip(L["All lists"], nil, lists == 1 and L["1 list"] or L("%d lists", lists), st.line == nil, lists > 0, function() st.line = nil; HB.canvasTop(); HB.Refresh() end, { L["All lists"], L["Everything on your lists together: get it and craft it in one go."] })
  for _, p in ipairs(mine) do
    local k = #MC.List(p[1])
    chip(L[PG.NAME[p[1]]], tostring(p[2]), k == 0 and L["list is empty"] or L("%d on its list", k), st.line == p[1], k > 0, function()
      st.line = p[1]
      local r = st.sel and MC.Rec(st.sel)
      if not r or r.s ~= p[1] then st.sel = nil end
      HB.canvasTop(); if HB.Side() then HB.Side().scroll:SetVerticalScroll(0) end
      HB.Refresh()
    end, { L[PG.NAME[p[1]]], L["Only this profession: its recipes, its list."] })
  end
end

-- ------------------------------------------------------------------ the left: your recipes, and the ones you're missing
local function groupOf(spell)
  local r = MC.Rec(spell)
  if not r.m then return (nameOf(spell):match("^(.-) %- ")) or L["Enchantments"] end
  local rec = D:Item(r.m)
  local f = C_Item and C_Item.GetItemClassInfo or GetItemClassInfo
  local ok, n = pcall(f or error, rec and rec[5] or -1)
  return ok and type(n) == "string" and not Q.Secret(n) and n ~= "" and n or L["Other things"]
end
local KIND = { trainer = "From a trainer", vendor = "Sold by a vendor", auction = "In the auction house", quest = "Quest rewards", rep = "For a reputation", drop = "Drops", none = "Nobody knows yet where" }
local FILTERS = { { "all", "All" }, { "can", "Can make" }, { "skill", "Gives skill" }, { "gold", "Makes gold" }, { "miss", "Missing" } }
-- (what sells for more than it costs: worked out once for a set of prices)
local pays, paysAt = {}, nil
local function profit(spell)
  local at = tostring(PG.freshAt or 0)
  if paysAt ~= at then pays, paysAt = {}, at end
  local v = pays[spell]
  if v == nil then
    local r = MC.Rec(spell)
    local worth = r.m and PG.Worth(r.m)
    v = worth and worth * max(1, PG.Yield(spell)) - (MC.Cost(spell)) or false
    pays[spell] = v
  end
  return v
end
local function left(s0, lw, st, lines, have)
  s0:Input(0, 0, lw, 24, st.q, function(t) st.q = t; HB.Soon(0.05) end, { hint = L["Search recipes"], max = 40, live = function(t) st.q = t; HB.Soon(0.2) end })
  local x, y = 0, 30
  for _, f in ipairs(FILTERS) do
    local w = s0:Button(0, -200, 0, 20, L[f[2]], nil)
    if x > 0 and x + w > lw then x, y = 0, y + 24 end
    s0:Button(x, y, min(w, lw), 20, L[f[2]], function() st.f = f[1]; HB.Refresh() end, { sel = st.f == f[1], dim = st.f ~= f[1] })
    x = x + w + 5
  end
  y = y + 30
  local q = st.q:lower():gsub("^%s+", ""):gsub("%s+$", "")
  local function hit(spell) return q == "" or nameOf(spell):lower():find(q, 1, true) ~= nil end
  local any
  local function rows(key, list, missing)
    local most = st.more[key] or PART
    for i, spell in ipairs(list) do
      if i > most then
        s0:Button(0, y + 2, 0, 20, L("%d more", #list - most), function() st.more[key] = most + PART; HB.Refresh() end); y = y + 26
        break
      end
      local r = MC.Rec(spell)
      local skill = have[r.s] or 1
      local need = missing and PG.SkillAt(spell, r)
      local n = not missing and MC.Can(spell) or 0
      s0:Card(0, y, lw, 26, { flat = st.sel ~= spell, sel = st.sel == spell, item = r.m, fn = function() pick(st, spell) end,
        tip = missing and { need > skill and L("Takes skill %d, you have %d.", need, skill) or L["Click: how to get it"] } or nil })
      s0:Icon(5, y + 4, 18, iconOf(spell), missing and true or qualOf(r), { grey = missing, alpha = missing and 0.8 or 1 })
      s0:Text(29, y + 6, lw - 66, nameOf(spell), 12, missing and (need > skill and "dim" or "text") or color(r, skill))
      s0:Text(lw - 7, y + 6, 32, missing and tostring(need) or n > 0 and (n >= 256 and "256+" or tostring(n)) or "", 12, missing and (need > skill and "bad" or "dim") or "text", { right = true })
      y = y + 27
    end
  end
  -- a group's head: folded or not (while you search every group is open)
  local function group(key, name, list, missing, shut)
    if #list == 0 then return end
    any = true
    local open = q ~= "" or st.open[key]
    if open == nil then open = not shut end
    s0:Card(0, y, lw, 24, { fn = function() st.open[key] = not open; HB.Refresh() end })
    s0:Text(9, y + 6, lw - 56, (open and "-  " or "+  ") .. name, 12, missing and "accent" or "gold")
    s0:Text(lw - 8, y + 6, 40, tostring(#list), 12, "dim", { right = true })
    y = y + 27
    if open then rows(key, list, missing); y = y + 3 end
  end
  local function keep(list, test) local out = {}; for _, s in ipairs(list) do if hit(s) and (not test or test(s)) then out[#out + 1] = s end end return out end
  local test = st.f == "can" and function(s) return MC.Can(s) > 0 end or st.f == "skill" and function(s) local r = MC.Rec(s); return PG.Chance(r, have[r.s] or 1) > 0 end
    or st.f == "gold" and function(s) return (profit(s) or 0) > 0 end or nil
  local one = #lines == 1
  for _, line in ipairs(lines) do
    local b = MC.Book(line)
    if st.f ~= "miss" then
      local mine = keep(b.mine, test)
      if one then
        local by, order = {}, {}
        for _, s in ipairs(mine) do local g = groupOf(s); if not by[g] then by[g] = {}; order[#order + 1] = g end table.insert(by[g], s) end
        table.sort(order)
        for _, g in ipairs(order) do group(line .. g, g, by[g]) end
      else group(line .. "mine", L[PG.NAME[line]], mine) end
      -- (until its window was open once Questicus can't tell which ones are yours)
      if not PG.HasRead(line) then
        local _, h = s0:Text(6, y + 2, lw - 12, L("Open %s once, so Questicus sees which recipes you have.", L[PG.NAME[line]]), 11, "accent", { wrap = true }); y = y + h + 5
        s0:Button(6, y, 0, 20, L["Open"], function() PG.Craft({ kind = "open", line = line, spell = 0, n = 1, read = true }) end); y = y + 28
        any = true
      end
    end
    if st.f == "all" or st.f == "miss" then
      local total = 0
      for _, k in ipairs(MC.KINDS) do total = total + #keep(b.miss[k] or {}) end
      if total > 0 then
        any = true
        s0:Text(4, y + 6, lw - 8, one and L["Missing recipes"] .. ": " .. total or L("%s, missing: %d", L[PG.NAME[line]], total), 12, "accent"); y = y + 26
        for _, k in ipairs(MC.KINDS) do group(line .. "x" .. k, L[KIND[k]], keep(b.miss[k] or {}), true, true) end
      end
    end
  end
  if not any then local _, h = s0:Text(4, y + 4, lw - 8, L["Nothing like that among the recipes."], 12, "dim", { wrap = true }); y = y + h + 10 end
  return y + 4
end

-- ------------------------------------------------------------------ the middle: the recipe you picked
local function flow(c, x, y, w, list)
  local bx = x
  for _, b in ipairs(list) do
    local bw = c:Button(0, -200, 0, 22, b[1], nil)
    if bx > x and bx + bw > x + w then bx, y = x, y + 26 end
    c:Button(bx, y, min(bw, w), 22, b[1], b[2], { tip = b[3], sel = b.sel })
    bx = bx + min(bw, w) + 6
  end
  return #list > 0 and y + 28 or y
end
local function coin(v, guess) return (guess and "~" or "") .. PG.Coin(v) end
local function middle(c, w, st, have)
  local spell = st.sel
  if not spell then c:Text(0, 6, w, L["Pick a recipe on the left."], 13, "dim", { wrap = true }); return 40 end
  local r = MC.Rec(spell)
  local line, skill = r.s, have[r.s] or 1
  local mine = PG.Known(spell)
  local kc, step = color(r, skill)
  local text, buttons = PW.How(spell)
  mine = mine or PW.Kind(spell, r) == "given"
  local q = r.m and D:Item(r.m)
  c:Card(0, 0, 46, 46, { item = r.m, flat = true })
  c:Icon(2, 2, 42, iconOf(spell), qualOf(r))
  local _, h = c:Text(56, 2, w - 58, nameOf(spell), 15, r.m and K.Qual(q and q[2] or 1) or "gold", { wrap = true, lines = 2 })
  local need = PG.SkillAt(spell, r)
  local _, h2 = c:Text(56, 5 + h, w - 58, mine and (step == 1 and L["Every craft gives a point."] or step == 4 and L["Gives no more points."] or L["Some crafts give a point."])
    or need > skill and L("You don't have it yet. It takes skill %d, you have %d.", need, skill) or L["You don't have it yet."], 12, mine and kc or need > skill and "bad" or "accent", { wrap = true })
  local y = max(52, 5 + h + h2 + 6)
  -- (one you don't have: how to get it comes first)
  if not mine then
    local top = y
    c:Text(12, y + 10, w - 24, L["How to get it"], 13, "accent"); y = y + 30
    local _, th = c:Text(12, y, w - 24, text or "", 12, "text", { wrap = true }); y = y + th + 8
    local list = {}
    for i, b in ipairs(buttons or {}) do list[i] = { b[1], b[2], b[3], sel = i == 1 } end
    y = flow(c, 12, y, w - 24, list) + 2
    c:Card(0, top, w, y - top, { under = true, line = "accent" })
    y = y + 10
  end
  local n = max(1, st.n or 1)
  c:Text(0, y, w - 90, L["What it takes"], 13, "accent"); c:Text(w, y + 1, 86, L("for %d", n), 12, "dim", { right = true }); y = y + 21
  local mats = {}
  for it, k in pairs(r.re) do mats[#mats + 1] = { it, k * n } end
  table.sort(mats, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  for _, m in ipairs(mats) do
    local item, want = m[1], m[2]
    local got = PG.Have(item)
    local miss = max(0, want - got)
    local nm, icon, iq, there = K.ItemLook(item)
    if not there then HB.loading = true end
    c:Card(0, y, w, 40, { item = item })
    c:Icon(7, y + 7, 26, icon, iq)
    local bw = 0
    if miss > 0 then
      local way, ways = MC.Way(item, line, have)
      local v, g = MC.Price(item, way)
      local word = way == "make" and L("Make %d", miss) or L[WAY[way]] .. (v > 0 and " " .. coin(v * miss, g) or "")
      bw = c:Button(w - 6, y + 9, 0, 22, word, #ways > 1 and function() MC.Turn(item, line); HB.Refresh() end or nil, { right = true, dim = #ways < 2, tip = #ways > 1 and L["Click: another way to get it"] or L["There is only one way to get it."] }) + 6
    end
    c:Text(41, y + 5, w - 46 - bw, nm, 12, "text")
    c:Text(41, y + 21, w - 46 - bw, L("%d of %d", min(got, want), want), 12, miss > 0 and "bad" or "good")
    y = y + 43
  end
  -- what one costs, what it sells for
  y = y + 6
  local cost, guess = MC.Cost(spell)
  local worth = r.m and PG.Worth(r.m)
  c:Text(0, y, w, L("Materials for one: %s", coin(cost, guess)), 12, "dim"); y = y + 17
  if r.m then
    local many = max(1, PG.Yield(spell))
    local plus = worth and worth * many - cost
    c:Text(0, y, w, worth and L("Sells for about %s", PG.Coin(worth * many)) .. "  (" .. (plus >= 0 and "+" or "-") .. PG.Coin(math.abs(plus)) .. ")" or L["No auction price seen for it yet."], 12, worth and (plus >= 0 and "good" or "bad") or "dim"); y = y + 17
  end
  y = y + 9
  local x = 0
  c:Button(x, y, 26, 24, "-", function() st.n = max(1, n - 1); HB.Refresh() end); x = x + 30
  c:Input(x, y, 46, 24, tostring(n), function(t) st.n = max(1, min(MC.MOST, floor(tonumber(t) or 1))); HB.Soon(0.05) end, { max = 3, tip = L["How many"] }); x = x + 50
  c:Button(x, y, 26, 24, "+", function() st.n = min(MC.MOST, n + 1); HB.Refresh() end); x = x + 32
  local can = mine and MC.Can(spell) or 0
  if can > 0 then c:Button(x, y, 0, 24, L("All I can: %d", can), function() st.n = min(MC.MOST, can); HB.Refresh() end) end
  y = y + 32
  local list = { { L["Put on the list"], function() MC.Add(spell, n); HB.Say(L("%s is on your %s list.", nameOf(spell), L[PG.NAME[line]])); HB.Refresh() end, L("Adds %d to your %s list.", n, L[PG.NAME[line]]) } }
  if mine then
    local key = "one:" .. spell
    local s = MC.State(spell, n, have, key)
    -- (only with what you have the way you want it: a part you'd rather buy isn't made behind your back)
    if s and (can > 0 or s.kind == "run") then
      list[2] = { PG.CraftText(s), function()
        PG.Craft(s, function() return MC.State(spell, n, select(2, PG.Mine()), key) end)
      end, PG.CraftTip(s, line, true), sel = s.kind ~= "short" }
    end
  end
  return flow(c, 0, y, w, list) + 4
end

-- ------------------------------------------------------------------ the right: your lists
local function big(c, x, y, w, title, sub, fn, main, tip)
  local _, h = c:Text(x + 8, y + 26, w - 16, sub, 11, "dim", { center = true, wrap = true, lines = 2 })
  c:Text(x + 8, y + 8, w - 16, title, 13, main and "gold" or "text", { center = true })
  c:Card(x, y, w, 26 + h + 9, { sel = main, fn = fn, tip = tip })
  return y + 26 + h + 9
end
local function nextText(lines)
  local x, why = MC.Next(lines)
  if not x then
    return why == "empty" and L["Nothing on it yet."] or why == "learn" and L["You need the recipe first."] or why == "bank" and L["Some of the materials are in your bank."] or L["Materials are missing."], nil
  end
  local s = x.state
  if s.kind == "run" then return L("%s: %d left", nameOf(s.spell), s.n), x end
  if s.kind == "busy" then return L["Once you're done with what you're making or casting now."], x end
  if s.kind == "open" then return L("Next click: opens %s", L[PG.NAME[s.line] or "Professions"]), x end
  if s.kind == "enchant" then return L("Next click: opens %s, pick the item there", nameOf(s.spell)), x end
  if s.kind == "train" or s.kind == "recipe" then return L("Learn %s first", nameOf(s.spell)), x end
  return L("Next click: %d %s", s.n, nameOf(s.spell)), x
end
function HB.CraftNext(lines) return (nextText(lines)) end
-- what lies in your bank for those lists, and the way there (BankHelp.lua)
local function bank(r0, rw, y, lines)
  local BH = Q.BankHelp
  local list = BH.List(lines)
  if #list == 0 then return y end
  local top = y
  r0:Text(14, y + 8, rw - 28, L["In your bank"], 13, "accent"); y = y + 28
  for i, o in ipairs(list) do
    if i > 6 then r0:Text(38, y, rw - 60, L("and %d more", #list - 6), 12, "dim"); y = y + 20 break end
    local nm, icon, iq, there = K.ItemLook(o.item)
    if not there then HB.loading = true end
    r0:Icon(14, y, 18, icon, iq)
    r0:Text(38, y + 2, rw - 90, nm, 12, "text")
    r0:Text(rw - 15, y + 2, 46, tostring(o.n), 12, "text", { right = true })
    y = y + 23
  end
  local _, area
  if not BH.Open() then _, area = BH.Nearest() end
  y = big(r0, 12, y + 3, rw - 24, BH.Busy() and L["Taking them out..."] or BH.Open() and L["Take them out"] or BH.Leading() and L["Stop leading me"] or L["Lead me to the bank"],
    BH.Open() and L["You're at the bank."] or area or L["No bank is known that you can use."], function() BH.Go(); HB.Soon() end, true,
    { L["In your bank"], L["At the bank you see each thing and what it is for, and it goes into your bags when you say yes."] }) + 7
  r0:Card(6, top, rw - 12, y - top, { under = true, line = "accent" })
  return y + 8
end
local function get(lines, only)
  local why = MC.Get(lines, only)
  if why == "on" then HB.Say(L["All of it is on your buying trip and your lists already."])
  elseif why == "all" then HB.Say(L["You have everything."])
  elseif why == "noek" then HB.Say(L["EyeKneed isn't loaded: it keeps the shopping list for the auction house."]) end
end
local function right(r0, rw, h, st, lines, have, mine)
  if not r0 then return 1 end
  local y = HB.TripBox(r0, rw)
  local top = y
  local one = #lines == 1 and st.line ~= nil
  local with = {}
  for _, l in ipairs(lines) do if #MC.List(l) > 0 then with[#with + 1] = l end end
  r0:Text(12, y + 11, rw - 24, one and L("%s list", L[PG.NAME[lines[1]]]) or L["All your lists"], 13, "accent")
  y = y + 34
  local flat = MC.Flat(with)
  local bag, all = MC.Plan(flat, PG.InBags), MC.Plan(flat)
  local at = 0
  for _, line in ipairs(with) do
    if not one then
      local bw = r0:Button(rw - 9, y + 1, 0, 20, L["Craft"], function() MC.Craft({ line }); HB.Soon() end, { right = true, dim = MC.Next({ line }) == nil, tip = { L["Craft only this list"], (nextText({ line })) } })
      r0:Text(12, y + 4, rw - 28 - bw, L[PG.NAME[line]], 12, "gold")
      y = y + 25
    end
    for _, e in ipairs(MC.List(line)) do
      at = at + 1
      local known = PG.Known(e.s) or PW.Kind(e.s, MC.Rec(e.s)) == "given"
      local word, tone
      if not known then word, tone = L["recipe missing"], "bad"
      elseif bag.ready[at] then word, tone = L["ready"], "good"
      elseif all.ready[at] then word, tone = L["in your bank"], "accent"
      elseif MC.Plan({ { s = e.s, n = e.n, line = line } }, PG.InBags).ready[1] then word, tone = L["enough, if made first"], "accent"
      else word, tone = L["materials missing"], "bad" end
      r0:Card(6, y, rw - 12, 36, { sel = st.sel == e.s, item = MC.Rec(e.s).m, fn = function() pick(st, e.s, e.n) end })
      r0:Icon(12, y + 7, 22, iconOf(e.s), qualOf(MC.Rec(e.s)))
      r0:Text(41, y + 4, rw - 134, nameOf(e.s), 12, "text")
      r0:Text(41, y + 19, rw - 134, word, 11, tone)
      local bx = rw - 12
      r0:Button(bx, y + 8, 20, 20, "+", function() MC.Set(e.s, e.n + 1) end, { right = true })
      r0:Text(bx - 54, y + 11, 32, tostring(e.n), 12, "text", { center = true })
      r0:Button(bx - 56, y + 8, 20, 20, "-", function() MC.Set(e.s, e.n - 1) end, { right = true, tip = e.n == 1 and L["Takes it off the list"] or nil })
      y = y + 39
    end
    y = y + 4
  end
  if #with == 0 then
    local _, th = r0:Text(12, y, rw - 24, one and L["Nothing on this list yet. Pick a recipe and put it here."] or L["Pick a recipe and put it on its list. Every profession keeps its own."], 12, "dim", { wrap = true })
    y = y + th + 12
    r0:Card(0, top, rw, y - top, { under = true })
    return y
  end
  local nt, nx = nextText(with)
  y = bank(r0, rw, y, with)
  y = big(r0, 6, y + 2, rw - 12, one and L["Craft this list"] or L["Craft all lists"], nt, function() if select(2, MC.Next(with)) == "bank" then if not Q.BankHelp.Leading() or Q.BankHelp.Open() then Q.BankHelp.Go() end else MC.Craft(with) end HB.Soon() end, nx ~= nil, { L["The game makes one recipe with each click. Parts come first."] }) + 10
  -- what is still to get
  r0:Rect(12, y, rw - 24, 1, "line", 0.8); y = y + 9
  r0:Text(12, y, rw - 24, L["Still to get"], 13, "accent"); y = y + 21
  local by, n = { make = {}, vendor = {}, ah = {}, farm = {} }, 0
  for item, k in pairs(all.make) do by.make[#by.make + 1] = { item, k } end
  for item, k in pairs(all.miss) do n = n + 1; table.insert(by[MC.Way(item, all.line[item], have)], { item, k }) end
  -- (one list alone: another one may count on the same things)
  local others = {}
  if one then
    for _, p in ipairs(mine) do
      if p[1] ~= lines[1] and #MC.List(p[1]) > 0 then for item, k in pairs(MC.Plan(MC.Flat({ p[1] })).use) do others[item] = others[item] or {}; table.insert(others[item], { p[1], k }) end end
    end
  end
  local function too(item)
    local o = others[item]
    if not o then return nil end
    local k, names = all.use[item] or 0, {}
    for _, e in ipairs(o) do k = k + e[2]; names[#names + 1] = L[PG.NAME[e[1]]] end
    return k > PG.Have(item) and L("%s wants it too", table.concat(names, ", ")) or nil
  end
  for _, way in ipairs({ "make", "vendor", "ah", "farm" }) do
    local list = by[way]
    if #list > 0 then
      table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
      local sum, guess = 0, false
      for _, m in ipairs(list) do local v, g = MC.Price(m[1], way); sum, guess = sum + v * m[2], guess or g end
      local bw = way ~= "make" and r0:Button(rw - 9, y, 0, 20, L["Get"], function() get(with, way) end, { right = true, tip = L["Only these. You're asked first, with the amount and the price of each."] }) or 0
      r0:Text(12, y + 3, rw - 26 - bw, ({ make = L["Make first"], vendor = L["From a vendor"], ah = L["Auction house"], farm = L["Farm"] })[way] .. (sum > 0 and Q.Color(T.HEX.gold, "  " .. coin(sum, guess)) or ""), 12, "dim")
      y = y + 23
      for _, m in ipairs(list) do
        local nm, icon, iq, there = K.ItemLook(m[1])
        if not there then HB.loading = true end
        local also = too(m[1])
        local line = all.line[m[1]]
        local _, ways = MC.Way(m[1], line, have)
        local _, g = MC.Price(m[1], way)
        r0:Card(6, y, rw - 12, also and 38 or 25, { flat = true, item = m[1], fn = #ways > 1 and function() local w2 = MC.Turn(m[1], line); if w2 then HB.Say(nm .. ": " .. L[WAY[w2]]) end end or nil,
          tip = { #ways > 1 and L["Click: another way to get it"] or false, g and L["Price: a guess - no auction price seen yet"] or false } })
        r0:Icon(12, y + 3, 18, icon, iq)
        r0:Text(37, y + 5, rw - 92, nm, 12, "text")
        r0:Text(rw - 13, y + 5, 46, tostring(m[2]), 12, "text", { right = true })
        if also then r0:Text(37, y + 21, rw - 50, also, 11, "accent") end
        y = y + (also and 40 or 27)
      end
      y = y + 5
    end
  end
  if n == 0 then
    local _, th = r0:Text(12, y, rw - 24, L["You have everything."], 12, "good", { wrap = true }); y = y + th + 6
    for item in pairs(all.use) do
      local also = too(item)
      if also then local _, th2 = r0:Text(12, y, rw - 24, itemName(item) .. ": " .. also, 12, "accent", { wrap = true }); y = y + th2 + 5 end
    end
  else
    local orders, sum = MC.Orders(with)
    y = big(r0, 6, y + 4, rw - 12, one and L["Get it for this list"] or L["Get it for all lists"],
      #orders == 0 and L["All of it is on your buying trip and your lists already."] or sum > 0 and L("about %s. You're asked before anything is bought.", PG.Coin(sum)) or L["Farm routes"], function() get(with) end, false) + 4
  end
  y = y + 6
  r0:Card(0, top, rw, y - top, { under = true })
  return y
end

-- ------------------------------------------------------------------ the page
function HB.CraftDraw(c, w, h, s0, lw, top, pw, r0, rw)
  local st = state()
  local mine, have = MC.Lines()
  local lines = scope(st, mine)
  head(top, pw, st, mine)
  -- (one is always picked: the first of the list, else the highest you have)
  local r = st.sel and MC.Rec(st.sel)
  if r and not have[r.s] then st.sel = nil end
  if not st.sel then
    for _, l in ipairs(lines) do local e = MC.List(l)[1]; if e and not st.sel then st.sel, st.n = e.s, e.n end end
    for _, l in ipairs(lines) do local s = MC.Book(l).mine[1]; if s and not st.sel then st.sel, st.n = s, 1 end end
  end
  local y2 = left(s0, lw, st, lines, have)
  local y1 = middle(c, w, st, have)
  local y3 = right(r0, rw, h, st, lines, have, mine)
  return y1, y2, y3
end
