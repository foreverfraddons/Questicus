-- The very first login, every later character, a bank alt (user 2026-12-26: "there needs to be more introduction information and an explanation
-- that you will be asked as you go along", "a 3rd option that says this is a bank alt and it completely disables questicus", "choosing the theme
-- and visual styles should be part of the first login, visual setting automatically set the same for every character").
local Q = Questicus
local L = Q.L
local T = Q.T
local F = {}
Q.First = F
local floor, max, min = math.floor, math.max, math.min

local win, c, foot
local W, H = 900, 520
local at, pages = 1, nil
local function reload() if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end end
F.Reload = reload
function F.Busy() return win ~= nil and win:IsShown() end
local function close() if win then win:Hide() end end

-- ------------------------------------------------------------------ the window
local paint
local function build()
  win = T.Window("QuesticusWelcome", W, H, "Questicus", nil)
  win:SetFrameStrata("DIALOG")
  win:SetPoint("CENTER", 0, 20)
  c = T.Kit.New(win, W - 60)
  c.scroll:SetPoint("TOPLEFT", 30, -44); c.scroll:SetPoint("BOTTOMRIGHT", -30, 58)
  F.canvas = c
  foot = T.Kit.New(win, W - 60)
  foot.scroll:SetPoint("BOTTOMLEFT", 30, 14); foot.scroll:SetPoint("BOTTOMRIGHT", -30, 14); foot.scroll:SetHeight(34)
  foot.nobar = true
  win:SetScript("OnHide", function(s) if s:IsShown() then return end if s.shut then local f = s.shut; s.shut = false; f() end end)
  win.shut = false
end
local function open(list)
  if not win then build() end
  pages, at = list, 1
  T.Scale(win, 1)
  win:Show()
  if win.Raise then win:Raise() end
  c.scroll:SetVerticalScroll(0)
  paint()
end
paint = function()
  if not (win and win:IsShown() and pages) then return end
  local p = pages[at]
  c:Begin()
  local h = p.draw(c, W - 60) or 0
  -- (one page: as high as it is. Several: all the same)
  win:SetHeight(#pages > 1 and H or max(240, min(H + 100, h + (p.foot and 66 or 110))))
  -- (no buttons at the foot: the page goes down to the edge)
  c.scroll:SetPoint("BOTTOMRIGHT", -30, p.foot and 16 or 58)
  c:Finish(h)
  foot:Begin()
  local w = W - 60
  if p.foot then p.foot(foot, w)
  else
    if at > 1 then foot:Button(0, 2, 110, 28, L["Back"], function() at = at - 1; paint() end)
    elseif p.skip then foot:Button(0, 2, 0, 28, L["Skip, I know my way"], function() at = #pages; paint() end) end
    if #pages > 1 then for i = 1, #pages do foot:Rect(w / 2 - #pages * 20 + (i - 1) * 40, 14, 30, 4, i == at and "accent" or "dim", i == at and 1 or 0.35) end end
    foot:Button(w, 2, 160, 28, at == #pages and L["Start questing"] or L["Next"], function()
      if at < #pages then at = at + 1; paint() else p.done() end
    end, { right = true, sel = true })
  end
  foot:Finish(32)
end
local function again() if win and win:IsShown() then Q.Throttle("firstpaint", 0.02, paint) end end
Q:On("QC_LOOK", again)
Q:On("QC_MODE_CHANGED", again)

-- big words and what's under them; returns the y below
local function head(k, w, title, sub)
  local _, h = k:Text(0, 0, w, title, 20, "gold", { wrap = true, lines = 2 })
  local y = h + 10
  if sub then local _, h2 = k:Text(0, y, w, sub, 13, "text", { wrap = true }); y = y + h2 + 16 end
  return y
end
local function facts(k, w, y, list)
  for _, f in ipairs(list) do
    k:Rect(0, y, w, 1, "line")
    k:Text(0, y + 12, 190, L[f[1]], 14, "accent", { wrap = true, lines = 2 })
    local _, h = k:Text(210, y + 12, w - 210, L[f[2]], 13, "text", { wrap = true })
    y = y + max(20, h) + 26
  end
  return y
end
-- choices as cards: { name, text, fn, sel, tip }
local function choices(k, x, y, w, list, h)
  h = h or 58
  for _, o in ipairs(list) do
    k:Card(x, y, w, h, { fn = o[3], sel = o[4], tip = o[5] })
    k:Text(x + 16, y + 11, w - 32, o[1], 15, "text")
    k:Text(x + 16, y + 33, w - 32, o[2], 12, "dim", { wrap = true, lines = max(1, floor((h - 38) / 14)) })
    y = y + h + 8
  end
  return y
end

-- ------------------------------------------------------------------ the very first login
local function welcome(k, w)
  local y = head(k, w, L["Welcome. I'm Questicus, your guide to 60 and beyond."], L["I look at your quests, your level and where you stand, and work out the best next thing to do. You follow the arrow. When something changes, the plan changes with it."])
  return facts(k, w, y, {
    { "Your route", "Which quests to take, in which order, and when to fly, train or hand in." },
    { "Your gear", "Which reward to pick, and where the next upgrade for your spec is." },
    { "Dungeons", "Bosses in order, your quests inside, and the loot that's better for you." },
    { "Everything else", "Professions, reputation, secrets, attunements and what to do at level 60." },
  })
end
local function asYouGo(k, w)
  local y = head(k, w, L["No long setup. We get to know each other as you play."], L["Everybody plays differently, so I won't ask about things you haven't met yet."])
  return facts(k, w, y, {
    { "I ask as you go", "Your first flight master, your first dungeon, your first choice of rewards: each time one short question, and then I do it your way." },
    { "I learn how you play", "How fast you travel and fight, and how long your quests really take. Your route is planned with your numbers, not with an average." },
    { "Nothing by itself", "I never click, buy or change anything unless you said so. Every question can be put off or turned down." },
    { "Got it wrong?", "Every answer has an Undo. Later you find them all on the Setup page: click the three lines at the top left of the guide, then Setup. Or type /qc setup." },
  })
end
-- one line of buttons: { value, name }, the one that holds lit
local function line(k, x, y, w, name, list, get, set)
  k:Text(0, y + 7, x - 12, L[name], 13, "text")
  local bw = floor((w - x + 6) / #list) - 6
  for i, o in ipairs(list) do k:Button(x + (i - 1) * (bw + 6), y, bw, 28, L[o[2]], function() set(o[1]); again() end, { sel = get() == o[1] }) end
  return y + 38
end
F.SIZES = { { 0.85, "Small" }, { 1, "Normal" }, { 1.2, "Large" } }
F.GLASS = { { 1, "Solid" }, { 0.85, "A little" }, { 0.65, "A lot" } }
local function near(v, list) local best, d; for _, o in ipairs(list) do local e = math.abs(o[1] - v); if not d or e < d then best, d = o[1], e end end return best end
local function look(k, w)
  local look = T.Look()
  local y = head(k, w, L["Make it look the way you like."], L["It changes while you pick. This counts for all your characters, and I won't ask again."])
  local E = Q.Ellesmere
  if E and E.Present and E.Present() then
    y = line(k, 140, y, w, "Look", { { true, "EllesmereUI's look" }, { false, "A theme of Questicus" } }, function() return E.On() end, function(v) Q.db.ellesmere = v; E.Apply(); T.Apply() end)
  end
  if not (E and E.Look and E.Look()) then
    local cw = floor((w - 20) / 3)
    for i, t in ipairs(T.THEMES) do
      local x, ty = ((i - 1) % 3) * (cw + 10), y + floor((i - 1) / 3) * 62
      local th = t[4] or T.CLASSIC
      k:Card(x, ty, cw, 54, { fill = th.bg, alpha = 1, line = T.ThemeKey() == t[1] and "accent" or th.line, fn = function() look.theme = t[1]; T.SetCorners(nil); T.Apply(); again() end, tip = t[3] and { L[t[2]], L[t[3]] } or nil })
      k:Rect(x + 2, ty + 2, cw - 4, 10, th.head1)
      k:Text(x + 14, ty + 19, cw - 28, L[t[2]], 14, th.gold)
      k:Rect(x + 14, ty + 40, 80, 3, th.accent)
      if T.ThemeKey() == t[1] then k:Icon(x + cw - 26, ty + 20, 16, "Interface\\RaidFrame\\ReadyCheck-Ready") end
    end
    y = y + math.ceil(#T.THEMES / 3) * 62 + 8
    y = line(k, 140, y, w, "Borders", T.BORDERS, function() return look.border or "theme" end, function(v) look.border = v; T.Apply() end)
    y = line(k, 140, y, w, "Corners", T.CORNERS, T.Corners, function(v) T.SetCorners(v); T.Apply() end)
  end
  y = line(k, 140, y, w, "See-through", F.GLASS, function() return near(look.alpha or 1, F.GLASS) end, function(v) look.alpha = v; T.Apply() end)
  y = line(k, 140, y, w, "Size", F.SIZES, function() return near(Q.db.guide.scale or 1, F.SIZES) end, function(v)
    Q.db.guide.scale = v
    local g = Q.Guide.Frame()
    if g then T.Scale(g, v) end
  end)
  k:Text(0, y + 2, w, L["Your own colours are in Options, Look."], 12, "dim")
  return y + 24
end
local PIC = { guide = "INV_Misc_Map_01", mine = "INV_Scroll_03" }
local function mode(k, w)
  local MO = Q.Modes
  local y = head(k, w, L["One question to start: how do you want to level?"], L["Pick what sounds like you. The mode is always written at the top of your guide, and two clicks change it."])
  local cw = floor((w - 12) / 2)
  for i, m in ipairs(MO.LIST) do
    local x, ty = ((i - 1) % 2) * (cw + 12), y + floor((i - 1) / 2) * 112
    local on = MO.Cur() == m[1]
    k:Card(x, ty, cw, 100, { sel = on, fn = function() MO.Pick(m[1], true); again() end })
    k:Icon(x + 18, ty + 18, 40, "Interface\\Icons\\" .. PIC[m[1]], on and "accent" or true)
    k:Text(x + 74, ty + 18, cw - 90, L[m[2]], 17, on and "gold" or "text")
    k:Text(x + 74, ty + 44, cw - 90, L[m[3]], 12, "dim", { wrap = true, lines = 3 })
  end
  y = y + 120
  k:Text(0, y, w, L["Which quests, in which order and what is done for you is yours to set, on the page Your guide: click the three lines at the top left of the guide."] .. " " .. L["That is all for now. The rest comes when you run into it."], 13, "dim", { wrap = true })
  return y + 24
end

-- setup is done: the guide comes, the route is worked out
function F.Done()
  Q.char.surveyDone, Q.char.setupSeen = true, true
  Q.db.introDone = true
  if win then win.shut = false end
  close()
  Q.Setup.Cfg()
  -- (started fresh: a profile of its own)
  Q.Profiles.Own()
  Q:Send("QC_PREFS_CHANGED")
  if Q.db.guide.shown ~= false then Q:ShowGuide() end
  Q:Print(L["route ready. Follow the guide and the arrow - have fun!"])
end
-- (closed with the x: it comes again at the next login; nothing is routed until then)
local function later() Q:Print(L["Type /qc setup when you want to start."]) end
function F.Intro()
  open({ { draw = welcome, skip = true }, { draw = asYouGo }, { draw = look }, { draw = mode, done = F.Done } })
  win.shut = later
end
-- just the level mode: a fresh start on a later character, "Start over"
function F.ModeOnly() open({ { draw = mode, done = F.Done } }); win.shut = not Q.char.surveyDone and later or false end

-- ------------------------------------------------------------------ every later character
function F.MakeBank()
  pcall(Q.Profiles.Leave)
  QuesticusChar.bankAlt = true
  reload()
end
local function none() end
local function next2(k, w)
  local PF = Q.Profiles
  local y = head(k, w, L["A new character. How do you want to play this one?"], L["No introduction this time, and it already looks like your others."])
  local list = {}
  -- (the one for new characters first, then the others: three at most, the page Your guide has all of them)
  local start = PF.Start()
  local function offer(p)
    if #list >= 3 then return end
    local us = PF.Users(p)
    list[#list + 1] = { L("Use the profile \"%s\"", p.name), (#us > 0 and L("Shared with %s: what you change here, they have too.", #us > 3 and L("%s and %d more", table.concat(us, ", ", 1, 3), #us - 3) or table.concat(us, ", ")) or L["Nobody uses it"]), function() if PF.Use(p.id, true) then F.Done() end end }
  end
  if start then offer(start); for _, p in ipairs(PF.List()) do if p ~= start then offer(p) end end end
  list[#list + 1] = { L["Start fresh"], L["Your own settings, and I ask as you go."], function() win.shut = false; F.ModeOnly() end }
  list[#list + 1] = { L["This is a bank alt"], L["Questicus stays completely off on this character: no guide, no pins, no questions. Only /qc on this character asks whether to turn it on. Reloads the interface once."], F.MakeBank }
  return choices(k, 0, y, w, list, 74)
end
function F.Next() open({ { draw = next2, foot = none } }); win.shut = later end

-- /qc on a bank alt
local function bank(k, w)
  local y = head(k, w, L["Questicus is off for this bank alt."], L["You turned it off on this character. It only comes back if you say so."])
  return choices(k, 0, y, w, {
    { L["Leave it off"], L["Nothing changes."], close },
    { L["Turn it on for this character"], L["Reloads the interface once, then asks how you want to play it."], function() QuesticusChar.bankAlt, QuesticusChar.surveyDone = nil, nil; reload() end },
  }, 62)
end
function F.Bank()
  if InCombatLockdown and InCombatLockdown() then Q:Print(L["Not in combat - try after the fight."]) return end
  open({ { draw = bank, foot = none } })
end

-- ------------------------------------------------------------------ players from before, a language pack that is off
-- (kept only once you said so: a /reload in between shows it again)
local function told(v) if win then win.shut = false end; Q.db.oldAsk = v; Q.char.setupSeen = true; Q.Setup.SetOften(v) end
local function known(k, w)
  local y = head(k, w, L["Questicus now sets itself up as you play."], L["Your settings and your look stay exactly as they are. If you like, I ask about things the next time you run into them."])
  y = choices(k, 0, y, w, {
    { L["Tell me about those"], L["One short question at a time, only about things you run into."], function() told("all"); close() end },
    { L["Leave everything as it is"], L["No questions. The Setup page has them all."], function() told("none"); close() end },
  }, 62)
  y = facts(k, w, y + 14, {
    { "Two modes", "Guide me plans your route by your settings, My quests only helps with what you pick up. The button beside Questicus' name swaps them." },
    { "Where it all is", "Click the three lines at the top left of the guide, then Setup. Or type /qc setup." },
  })
  return y
end
function F.Known()
  open({ { draw = known, foot = none } })
  win.shut = function() if not Q.char.setupSeen then told("none") end end
end
local function lang(name, code)
  return function(k, w)
    local y = head(k, w, L("Your game is in %s. Questicus too?", name), L["Its language pack came with Questicus and is turned off in the AddOns list."])
    return choices(k, 0, y, w, {
      { L("Yes, in %s", name), L["Turns the pack on and reloads the interface once. Counts for every character."], function()
          local on = C_AddOns and C_AddOns.EnableAddOn or EnableAddOn
          if on then pcall(on, "Questicus_" .. code) end
          QuesticusDB.lang, QuesticusDB.langAsked = nil, true
          reload()
        end },
      { L["No, in English"], L["Names stay as the game shows them."], function() win.shut = false; Q.db.langAsked = true; close(); F.Start() end },
    }, 62)
  end
end

-- ------------------------------------------------------------------ at login
function F.Start()
  F.begun = true
  if Q.off or Q.CollectOnly and Q.CollectOnly() then return end
  local ch, db = Q.char, Q.db
  -- (a language pack that is turned off: asked once for the account)
  if not db.langAsked and (QuesticusDB.lang or "auto") == "auto" then
    local code = Q.GameLang()
    if code ~= "enUS" and Q.LangPack(code) == "off" and Q.LangFontOK(code) then
      for _, l in ipairs(Q.LANGS) do if l.code == code then open({ { draw = lang(l.name, code), foot = none } }); win.shut = function() db.langAsked = true; F.Start() end; return end end
    end
  end
  if ch.surveyDone then
    -- (you know Questicus already: your settings stay, one card for the account)
    db.introDone = true
    if not ch.setupSeen then if db.oldAsk then told(db.oldAsk) else F.Known() end end
    return
  end
  if not db.introDone and not db.surveyNever then return F.Intro() end
  -- (setup was turned off for good: like the others, without a question)
  if db.surveyNever then if not Q.Profiles.Like(Q.Profiles.Start()) then Q.Setup.SetOften("none") end return F.Done() end
  F.Next()
end
-- for other addons whose own first steps come after ours (EyeKneed, R-11): are the first pages, the layout editor or "What's new" open or
-- still to come at this login? Closed or skipped: no. The questions as you play don't count
function Q:SetupBusy()
  if Q.off then return false end
  if not (Q.db and Q.char and F.begun) then return true end
  return F.Busy() or Q.News.Coming() or Q.Layout ~= nil and Q.Layout:Active() or false
end
-- (the database could not even be loaded: nothing comes any more)
Q:On("PLAYER_LOGIN", function() Q.After(10, function() if not F.wait and not Q.Data:Ready() then F.begun = true end end) end)
Q:On("QC_READY", function(ok)
  -- (nothing asks until this is through)
  if not ok then F.begun = true end
  if ok then Q.After(3, function() if not (InCombatLockdown and InCombatLockdown()) then F.Start() else F.wait = true end end) end
end)
Q:On("PLAYER_REGEN_ENABLED", function() if F.wait then F.wait = nil; Q.After(1, F.Start) end end)

local function command()
  if not Q.char.surveyDone then if Q.db.introDone then F.Next() else F.Intro() end return end
  Q.Hub.Show("setup")
end
Q:Command("setup", "everything Questicus can ask you, and your answers", command)
Q:Command("survey", "the same as /qc setup", command)
