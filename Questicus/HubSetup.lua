-- The big window's page "Setup": what Questicus can ask, what holds now, and the way to set or change it here. What there is: Setup.lua.
local Q = Questicus
local L = Q.L
local T = Q.T
local HB = Q.Hub
local SU = Q.Setup
local floor, max = math.floor, math.max

HB.Page({ key = "setup", order = 98, title = "Setup", icon = "Interface\\Icons\\INV_Misc_Note_01", enter = function(g) local st = HB.St("setup"); st.open, st.sure = nil, nil; if g then st.group = g end end, draw = function(c, w)
  local st = HB.St("setup")
  local n, all = SU.Count()
  local y = c:Head(L["Setup"], L("%d of %d things are answered. The rest is asked when you run into it, or set it here now.", n, all), w)
  -- how often it asks
  c:Text(0, y + 6, w * 0.4, L["Questions while you play"], 13, "text")
  local o = SU.Often()
  local function often(v) return function() SU.SetOften(v); HB.Soon() end end
  c:Tabs(w, y, { { L["All"], often("all"), o == "all" }, { L["Only the big ones"], often("big"), o == "big" }, { L["None"], often("none"), o == "none" } })
  y = y + 38
  -- the groups
  st.group = st.group or SU.GROUPS[1]
  -- (two lines of them: the words have room in every language)
  local per = math.ceil(#SU.GROUPS / 2)
  local gw = floor((w + 6) / per) - 6
  for i, g in ipairs(SU.GROUPS) do c:Button(((i - 1) % per) * (gw + 6), y + floor((i - 1) / per) * 32, gw, 28, L[g], function() st.group, st.open = g, nil; HB.Soon() end, { sel = st.group == g }) end
  y = y + 72
  for _, e in ipairs(SU.ITEMS) do
    if e.group == st.group then
      local said = SU.Said(e.key)
      local i, a = SU.Now(e)
      local open = st.open == e.key
      c:Rect(0, y, w, 1, "line")
      c:Text(0, y + 10, w * 0.45, L[e.name], 14, "text")
      local closed = not e.moment or o == "none" or o == "big" and e.size ~= "C" or SU.Cfg().never[e.key] or (SU.Cfg().later[e.key] or 0) >= 2
      c:Text(0, y + 31, w * 0.45, said and L["You answered this."] or closed and L["Not asked while you play."] or L("Asked when: %s", L[e.moment]), 11, "dim")
      local bw = c:Button(w, y + 13, 0, 24, open and L["Close"] or said and L["Change"] or L["Set now"], function() st.open = not open and e.key or nil; HB.Soon() end, { right = true, sel = open })
      c:Text(w - bw - 14, y + 18, w * 0.55 - bw - 24, a and (said and L[a[1]] or L("For now: %s", L[a[1]])) or e.key == "spec" and L["Not picked yet"] or L["Your own mix"], 13, said and "gold" or "dim", { right = true })
      y = y + 52
      if open then
        c:Text(12, y, w - 24, L[e.question], 14, "gold")
        local _, h = c:Text(12, y + 22, w - 24, L[e.text], 12, "text", { wrap = true })
        y = y + 32 + h
        local list = {}
        for k, x in ipairs(SU.Answers(e)) do if not x.when or x.when() then list[#list + 1] = { x[1], x[2], k } end end
        local cols = #list > 2 and 3 or 2
        local cw = floor((w - 24 + 8) / cols) - 8
        for k, x in ipairs(list) do
          local cx, cy = 12 + ((k - 1) % cols) * (cw + 8), y + floor((k - 1) / cols) * 54
          c:Card(cx, cy, cw, 46, { sel = i == x[3], fn = function() local pg = SU.Answers(e)[x[3]].page; if pg then return pg() end SU.Answer(e.key, x[3]); HB.Soon() end, tip = x[2] ~= "" and { L[x[1]], L[x[2]] } or nil })
          c:Text(cx + 12, cy + (x[2] ~= "" and 8 or 16), cw - 24, L[x[1]], 13, i == x[3] and "gold" or "text")
          if x[2] ~= "" then c:Text(cx + 12, cy + 27, cw - 24, L[x[2]], 11, "dim") end
        end
        y = y + math.ceil(#list / cols) * 54 + 8
      end
    end
  end
  if st.group == "Gear" then
    c:Rect(0, y, w, 1, "line")
    c:Text(0, y + 10, w * 0.6, L["Stats and weapons"], 14, "text")
    c:Text(0, y + 31, w * 0.7, L["Which stats matter most to you, and the weapon types you actually use."], 11, "dim")
    c:Button(w, y + 13, 0, 24, L["Open"], function() Q.StatPick.Show() end, { right = true })
    y = y + 52
  end
  c:Rect(0, y, w, 1, "line")
  y = y + 14
  local x = 0
  local function button(text, fn, o2) x = x + c:Button(x, y, 0, 26, text, fn, o2) + 8; if x > w - 160 then x = 0; y = y + 34 end end
  button(L["Change the mode"], function() HB.Show("mode") end)
  button(L["Use this for my other characters"], function() SU.SetLike(true); HB.Say(L["New characters can start like this one."]) end, { tip = { L["Use this for my other characters"], L["\"Like my other characters\" on a new character copies this one from now on. Without it, the one you played last."] } })
  button(L["The look"], function() if Q.ShowOptions then Q:ShowOptions("Look") end end, { tip = L["The same on every character."] })
  button(st.sure == "again" and L["Ask me everything again?"] or L["Start over"], function()
    if st.sure == "again" then st.sure = nil; SU.Again(); Q.First.ModeOnly() else st.sure = "again" end
    HB.Soon()
  end, { tip = { L["Start over"], L["Every question can come again, and you pick your mode anew. Your settings stay until you answer."] } })
  button(st.sure == "bank" and L["Really turn it off here?"] or L["This is a bank alt"], function()
    if st.sure == "bank" then st.sure = nil; Q.First.MakeBank() else st.sure = "bank" end
    HB.Soon()
  end, { tip = { L["This is a bank alt"], L["Questicus stays completely off on this character: no guide, no pins, no questions. Only /qc on this character asks whether to turn it on. Reloads the interface once."] } })
  return y + 44
end })
Q:On("QC_SETUP", function() if HB.Shown("setup") then HB.Soon() end end)
