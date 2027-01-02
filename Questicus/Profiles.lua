-- Profiles: your settings under a name, for as many characters as you like, and as a text to copy to somebody else (user 2026-12-27: "Change use
-- this for my other characters to a profile selector, with import and export options"). Every character plays one. What you change goes into it, and
-- the other characters that use it have it at their next login. What belongs to a character stays with it (Guide me or My quests, its spec, stats,
-- professions, endgame goals: Setup.lua, SU.Pack). The look is one for all characters: it only travels in the text, and is taken from there when
-- you say so. The page: HubMode.lua. A new character: First.lua. A character of an older version, with its modes: MO.Settle (Modes.lua).
local Q = Questicus
local L = Q.L
local T, P = Q.T, Q.Planner
local SU, MO = Q.Setup, Q.Modes
local copy = SU.Copy
local PF = {}
Q.Profiles = PF
PF.MOST, PF.NAME = 30, 24                -- (so many can be made; the one every character gets by itself always fits)

-- Q.db.profiles = { no = counter, list = { { id, name, data = { prefs, setup }, rev = counts its changes, users = { ["Name-Realm"] = true },
-- by = made for that character, which hasn't been here yet } },
-- start = the one new characters are offered first, last = the one played last }; Q.char.profile = id, Q.char.profileRev = the rev it has
local function who() return tostring(Q.player and Q.player.name) .. "-" .. tostring(GetRealmName and GetRealmName() or "") end
local function short(w) return (tostring(w):match("^([^%-]+)")) or tostring(w) end
local function good(d) return type(d) == "table" and type(d.prefs) == "table" and type(d.setup) == "table" end
local checked
local function cfg()
  local db = Q.db
  local c = db.profiles
  if type(c) ~= "table" or type(c.list) ~= "table" then
    c = { no = 0, list = {} }
    db.profiles = c
    -- (from before there were profiles: the character that was the example for new ones. It takes it over at its next login)
    local l = db.like
    if type(l) == "table" and type(l.prefs) == "table" and type(l.who) == "string" then
      local was = copy(l.prefs)
      MO.Settle({ modes = copy(l.modes) }, was)
      was.unguided = nil
      c.no = 1
      c.list[1] = { id = "p1", name = short(l.who), data = { prefs = was, setup = type(l.setup) == "table" and l.setup or {} }, rev = 1, users = {}, by = l.who }
      c.last = "p1"
      if l.fixed then c.start = "p1" end
    end
    db.like = nil
  end
  if checked ~= c then
    checked = c
    for i = #c.list, 1, -1 do
      local p = c.list[i]
      if type(p) ~= "table" or type(p.id) ~= "string" or not good(p.data) then table.remove(c.list, i)
      else
        if type(p.users) ~= "table" then p.users = {} end
        if type(p.name) ~= "string" or p.name == "" then p.name = L["My profile"] end
        p.rev = tonumber(p.rev) or 1
      end
    end
    c.no = tonumber(c.no) or 0
    for _, p in ipairs(c.list) do c.no = math.max(c.no, tonumber(p.id:match("%d+")) or 0) end
  end
  return c
end
function PF.List() return cfg().list end
function PF.Find(id) for i, p in ipairs(cfg().list) do if p.id == id then return p, i end end end
function PF.Cur() return Q.char and Q.char.profile and PF.Find(Q.char.profile) or nil end
-- the one offered first to a new character: the one you said, else the one you played last
function PF.Start() local c = cfg(); return PF.Find(c.start) or PF.Find(c.last) or c.list[1] end
function PF.IsStart(p) return cfg().start == p.id end
function PF.SetStart(p) local c = cfg(); c.start = c.start ~= p.id and p.id or nil end

-- ------------------------------------------------------------------ names
function PF.Clean(name, most)
  name = type(name) == "string" and name:gsub("[|%c]", ""):match("^%s*(.-)%s*$") or ""
  local out, n = "", 0
  local i = 1
  while i <= #name and n < (most or PF.NAME) do
    -- (a letter of one to four bytes; a piece of one - a text comes from anywhere - is left out)
    local ch = name:match("^[%z\1-\127]", i) or name:match("^[\194-\223][\128-\191]", i) or name:match("^[\224-\239][\128-\191][\128-\191]", i)
      or name:match("^[\240-\244][\128-\191][\128-\191][\128-\191]", i)
    if ch then out, n = out .. ch, n + 1 end
    i = i + (ch and #ch or 1)
  end
  return (out:match("^(.-)%s*$"))
end
-- a name nobody has yet
function PF.Free(name, but)
  name = PF.Clean(name)
  if name == "" then name = L["My profile"] end
  local taken = {}
  for _, p in ipairs(cfg().list) do if p ~= but then taken[tostring(p.name):lower()] = true end end
  local n, out = 1, name
  while taken[out:lower()] do n = n + 1; out = PF.Clean(name, PF.NAME - 1 - #tostring(n)) .. " " .. n end
  return out
end
function PF.Rename(p, name) p.name = PF.Free(name, p); Q:Send("QC_SETUP") end
-- the characters that use it, yours first
function PF.Users(p)
  local out, me = {}, who()
  for w in pairs(p.users) do if w ~= me then out[#out + 1] = short(w) end end
  table.sort(out)
  if p.users[me] then table.insert(out, 1, short(me)) end
  return out
end
-- the same as one line: "Astrea, Bram and 2 more"
function PF.UsedBy(p, most)
  local l = PF.Users(p)
  if #l == 0 then return L["Nobody uses it"] end
  if #l <= most + 1 then return table.concat(l, ", ") end
  return L("%s and %d more", table.concat(l, ", ", 1, most), #l - most)
end

-- ------------------------------------------------------------------ keeping them
local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
local function plays() return Q.char and Q.char.surveyDone and Q.prefs and not Q.char.bankAlt and not (Q.CollectOnly and Q.CollectOnly()) end
local function join(p)
  local me = who()
  for _, o in ipairs(cfg().list) do o.users[me] = nil end
  p.users[me] = true
  -- (somebody plays it: from now on it is his, the character it was made from gets its own)
  p.by = nil
  Q.char.profile, Q.char.profileRev = p.id, p.rev
  cfg().last = p.id
end
-- own: the one a character gets by itself
local function add(name, data, own)
  local c = cfg()
  if not own and #c.list >= PF.MOST then return nil end
  c.no = c.no + 1
  local p = { id = "p" .. c.no, name = PF.Free(name), data = data, rev = 1, users = {} }
  c.list[#c.list + 1] = p
  return p
end
PF.Add = add
function PF.Full() Q:Print(L("You have %d profiles, that's as many as there can be. Delete one first.", PF.MOST)) end
-- what this character has now goes into its profile
function PF.Save()
  local p = plays() and PF.Cur()
  -- (somebody else changed it while this one wasn't playing with Questicus - a bank alt, recording only: theirs counts)
  if not p or p.rev ~= Q.char.profileRev then return end
  local d = SU.Pack()
  if not same(d, p.data) then p.data, p.rev = d, (p.rev or 0) + 1 end
  Q.char.profileRev = p.rev
end
-- this character has none yet, or its profile was deleted: one of its own, with everything as it is
function PF.Own()
  if not plays() or PF.Cur() then return PF.Cur() end
  local me = who()
  for _, p in ipairs(cfg().list) do if p.by == me then join(p); PF.Save(); return p end end
  local p = add(short(me), SU.Pack(), true)
  join(p)
  return p
end
-- it plays without Questicus from now on (a bank alt), or starts over: what it has is nobody's
function PF.Leave()
  if not Q.char then return end
  PF.Save()
  local me = who()
  for _, p in ipairs(cfg().list) do p.users[me] = nil end
  Q.char.profile, Q.char.profileRev = nil, nil
end
-- (Core.lua, before anything reads the settings)
function PF.Login()
  if not (Q.char and Q.prefs) then return end
  -- (of an older version: its modes. Of every character, also a bank alt or one that never finished setup: later they'd lie on top of a profile)
  local modes = MO.Settle(Q.char, Q.prefs)
  if not plays() then PF.Modes(modes) return end
  local p = PF.Cur()
  -- (the account's file was lost or is another one: a profile with this number that this character never used)
  if p and not p.users[who()] then p, Q.char.profile = nil, nil end
  if not p then PF.Own(); PF.Modes(modes) return end
  -- (another character changed it since)
  if p.rev ~= Q.char.profileRev then
    local h = Q.prefs.hearth ~= false
    SU.Unpack(p.data)
    if (Q.prefs.hearth ~= false) ~= h then PF.hearth = true end
  end
  join(p)
  PF.Modes(modes)
end
-- the modes it had changed or made in an older version: a profile for each
function PF.Modes(modes)
  local d = #modes > 0 and SU.Pack()
  for _, m in ipairs(modes) do
    local x = copy(d)
    for k, v in pairs(m[2]) do if not SU.Own(k) then x.prefs[k] = v end end
    local has = false
    for _, p in ipairs(cfg().list) do if same(p.data.prefs, x.prefs) then has = true end end
    -- (what somebody set up is never lost, whatever the number)
    if not has then add(m[1], x, true) end
  end
end
-- (recording only, or a bank alt, is over)
function PF.Back() if plays() then PF.Login(); if Q.Gather then Q.Gather.Push(true) end end end
-- (EverArrow keeps the hearthstone's setting too: told the same)
Q:On("QC_READY", function() if PF.hearth then PF.hearth = nil; Q.After(1, function() Q.Flight.SetHearth(Q.prefs.hearth ~= false) end) end end)
Q:On("PLAYER_LOGOUT", function() if Q.db and Q.char then pcall(PF.Save) end end)

-- ------------------------------------------------------------------ choosing
-- (what others keep as well: the hearthstone in EverArrow, the herbs and ore along the way)
local function told(h)
  if (Q.prefs.hearth ~= false) ~= h then Q.Flight.SetHearth(Q.prefs.hearth ~= false) end
  if Q.Gather then Q.Gather.Push(true) end
end
-- this character plays that one from now on. What it had stays in the profile it had. quiet: nothing in chat (a new character)
function PF.Use(id, quiet)
  local p = PF.Find(id)
  if not p then return false end
  if p == PF.Cur() then return true end
  if P.Syncing() then Q:Print(L("You follow %s's route - stop following first (/qc sync).", P.sync and P.sync.leader or "?")) return false end
  if plays() then PF.Own(); PF.Save() end
  local h = Q.prefs.hearth ~= false
  SU.Unpack(p.data)
  join(p)
  told(h)
  if not quiet then SU.Show(); Q:Print(L("Profile: %s.", p.name)) end
  return true
end
-- a new one with everything as it is now, and this character plays it
function PF.New(name)
  if not plays() then return nil end
  PF.Save()
  local cur = PF.Cur()
  local p = add(name or cur and cur.name, SU.Pack())
  if not p then PF.Full() return nil end
  join(p)
  Q:Send("QC_SETUP")
  return p
end
-- the settings of one for this character, in a profile of its own (a new character while setup is turned off for good)
function PF.Like(p)
  if not p then return false end
  local h = Q.prefs.hearth ~= false
  SU.Unpack(p.data)
  told(h)
  return true
end
-- never the one you play. Characters that use it make one of their own from what they have at their next login
function PF.Delete(id)
  local p, i = PF.Find(id)
  local c = cfg()
  if not p or p == PF.Cur() then return false end
  table.remove(c.list, i)
  if c.start == id then c.start = nil end
  if c.last == id then c.last = Q.char.profile end
  Q:Send("QC_SETUP")
  return true
end

-- ------------------------------------------------------------------ what may be in a text
-- a text comes from anywhere: only settings Questicus knows, each only with a value it can have. Everything else is left out
local ONOFF = "onoff"
local function one(...) local t = {}; for _, v in ipairs({ ... }) do t[v] = true end return t end
local function ofList(l) local t = {}; for _, e in ipairs(l) do t[e[1]] = true end return t end
local function fits(rule, v)
  if rule == ONOFF then return type(v) == "boolean" end
  if rule.lo then return type(v) == "number" and v == v and v >= rule.lo and v <= rule.hi and (not rule.whole or v % 1 == 0) end
  return (type(v) == "string" or type(v) == "number") and rule[v] == true
end
local PREFS = { style = one("speed", "balanced", "complete"), order = one("best", "low", "zone"), breadcrumbs = one("skip", "useful", "all"), elite = one("solo", "some", "group"),
  gear = one("route", "onway", "off"), levelRange = { lo = 0, hi = 10, whole = true }, levelBelow = { lo = 0, hi = 60, whole = true } }
for _, k in ipairs(MO.KEYS) do PREFS[k] = PREFS[k] or ONOFF end
for _, k in ipairs({ "gather", "autoAccept", "autoTurnIn", "autoReward", "hearth", "flights", "autoFly", "gearTip", "partySync", "runGuide", "todayMenu", "enchHint", "collectTracker" }) do PREFS[k] = ONOFF end
PF.PREFS = PREFS
local function sift(rules, t)
  local out = {}
  if type(t) == "table" then for k, r in pairs(rules) do local v = t[k]; if v ~= nil and fits(r, v) then out[k] = v end end end
  return out
end
local function cleanSetup(s)
  s = type(s) == "table" and s or {}
  local out = { ans = {}, never = {}, later = {} }
  for _, e in ipairs(SU.ITEMS) do
    local k = e.key
    if not SU.OwnQuestion(k) then
      if type(s.ans) == "table" and s.ans[k] == true then out.ans[k] = true end
      if type(s.never) == "table" and s.never[k] == true then out.never[k] = true end
      local n = type(s.later) == "table" and s.later[k]
      if fits({ lo = 1, hi = 99, whole = true }, n) then out.later[k] = n end
    end
  end
  if s.often == "big" or s.often == "none" then out.often = s.often end
  return out
end
function PF.CleanData(d) return { prefs = sift(PREFS, d.prefs), setup = cleanSetup(d.setup) } end

-- ------------------------------------------------------------------ the look, the map and the guide window (one for all characters)
local SIZE = { lo = 0.5, hi = 2 }
-- { name in the text, its rule, get, set }
-- (d: what it is while you never chose. A text says that too, or the look of who takes it would stay in those places)
local function at(box, k, d) return function() local v = box()[k]; if v == nil then return d end return v end, function(v) box()[k] = v end end
local guide, pins = function() return Q.db.guide end, function() return Q.db.pins end
local LOOK = {}
local function look(name, rule, get, set) LOOK[#LOOK + 1] = { name, rule, get, set } end
look("theme", ofList(T.THEMES), at(T.Look, "theme"))
look("border", ofList(T.BORDERS), at(T.Look, "border", "theme"))
look("corners", ofList(T.CORNERS), at(T.Look, "corners"))
look("alpha", { lo = 0.19, hi = 1 }, at(T.Look, "alpha", 1))
look("scale", SIZE, at(guide, "scale", 1))
look("icons", ONOFF, at(guide, "icons"))
for _, k in ipairs({ "world", "minimap", "objectives", "others", "areas", "areasNext", "mmRoute" }) do look("pin_" .. k, ONOFF, at(pins, k)) end
look("pin_mobs", one("all", "few", "area", "none"), at(pins, "mmMobs", "few"))
look("pin_area", one("light", "medium"), at(pins, "mmArea", "medium"))
look("pin_group", { lo = 0.6, hi = 2 }, at(pins, "mmGroup", 1))
look("pin_size", SIZE, at(pins, "size"))
look("bar", one("inside", "beside", "hover", "off"), function() return Q.Hub.Bar() end, function(v) local c = Q.Hub.Cfg(); c.bar, c.barWas = v, v ~= "off" and v or c.barWas end)
look("tuck", ofList(Q.Tuck.STYLES), function() return Q.Tuck.Picked() end, function(v) Q.Tuck.SetStyle(v) end)
for _, k in ipairs(Q.Tuck.AUTO) do look("tuck_" .. k, ONOFF, function() return Q.Tuck.Cfg().auto[k] == true end, function(v) Q.Tuck.Cfg().auto[k] = v end) end
look("run", one("small", "normal", "large"), function() return Q.RunWindow.Size() end, function(v) if v ~= Q.RunWindow.Size() then Q.RunWindow.SetSize(v) end end)
look("run_alpha", { lo = 0.19, hi = 1 }, function() return Q.RunWindow.Cfg().alpha or 1 end, function(v) Q.RunWindow.Cfg().alpha = v end)
look("run_on", ONOFF, function() return Q.db.bossTracker ~= false end, function(v) Q.db.bossTracker = v end)
local function cleanColors(t)
  local out = {}
  for _, r in ipairs(T.ROLES) do
    local c = type(t) == "table" and t[r[1]]
    if type(c) == "table" and fits({ lo = 0, hi = 1 }, c[1]) and fits({ lo = 0, hi = 1 }, c[2]) and fits({ lo = 0, hi = 1 }, c[3]) then out[r[1]] = { c[1], c[2], c[3] } end
  end
  return next(out) and out or nil
end
function PF.PackLook()
  local out = { colors = cleanColors(T.Look().colors) }
  for _, e in ipairs(LOOK) do local v = e[3](); if v ~= nil and fits(e[2], v) then out[e[1]] = v end end
  -- (what it is without a choice of yours, too: a theme that changes later doesn't change what you sent)
  out.theme, out.corners = T.ThemeKey(), out.corners or T.Corners()
  return out
end
local function cleanLook(l)
  if type(l) ~= "table" then return nil end
  local out = { colors = cleanColors(l.colors) }
  for _, e in ipairs(LOOK) do local v = l[e[1]]; if v ~= nil and fits(e[2], v) then out[e[1]] = v end end
  return next(out) and out or nil
end
function PF.UseLook(l)
  local k = T.Look()
  k.border, k.alpha, k.square, k.colors = nil, nil, nil, copy(l.colors)
  for _, e in ipairs(LOOK) do if l[e[1]] ~= nil then e[4](l[e[1]]) end end
  T.Apply()
  local g = Q.Guide.Frame()
  if g then T.Scale(g, Q.db.guide.scale or 1) end
end

-- ------------------------------------------------------------------ as a text
-- "QCP1:" + the values, in letters and digits only + ":" + a sum that shows whether all of it arrived. Never run as code
local HEAD = "QCP"
PF.VERSION, PF.LONG = 1, 60000
local function write(v, out)
  local t = type(v)
  if t == "string" then out[#out + 1] = "s" .. #v .. ":" .. v
  elseif t == "number" then out[#out + 1] = "n" .. ("%.10g"):format(v) .. ";"
  elseif t == "boolean" then out[#out + 1] = v and "y" or "x"
  elseif t == "table" then
    local ks = {}
    for k in pairs(v) do if type(k) == "string" or type(k) == "number" then ks[#ks + 1] = k end end
    table.sort(ks, function(a, b) if type(a) ~= type(b) then return type(a) == "number" end return a < b end)
    out[#out + 1] = "t"
    for _, k in ipairs(ks) do write(k, out); write(v[k], out) end
    out[#out + 1] = "e"
  else out[#out + 1] = "x" end
end
-- the value at i and where the next one starts; nil: not one of ours
local function read(s, i, deep, left)
  left.n = left.n - 1
  if left.n < 0 or deep > 8 then return nil end
  local c = s:sub(i, i)
  if c == "y" then return true, i + 1 elseif c == "x" then return false, i + 1 end
  if c == "n" then
    local v, e = s:match("^n(%-?[%d%.e%+%-]+);()", i)
    v = tonumber(v)
    if not v or v ~= v or v > 1e9 or v < -1e9 then return nil end
    return v, e
  end
  if c == "s" then
    local n, from = s:match("^s(%d%d?%d?%d?):()", i)
    n = tonumber(n)
    if not n or from + n - 1 > #s then return nil end
    return s:sub(from, from + n - 1), from + n
  end
  if c ~= "t" then return nil end
  local t = {}
  i = i + 1
  while s:sub(i, i) ~= "e" do
    local k, j = read(s, i, deep + 1, left)
    if j == nil or type(k) ~= "string" and type(k) ~= "number" then return nil end
    local v, m = read(s, j, deep + 1, left)
    if m == nil then return nil end
    t[k], i = v, m
  end
  return t, i + 1
end
local ABC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local VAL = {}
for i = 1, 64 do VAL[ABC:byte(i)] = i - 1 end
local floor = math.floor
local function encode(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    for k = 1, (c and 4 or b and 3 or 2) do local x = floor(n / 64 ^ (4 - k)) % 64; out[#out + 1] = ABC:sub(x + 1, x + 1) end
  end
  return table.concat(out)
end
local function decode(s)
  if #s % 4 == 1 then return nil end
  local out = {}
  for i = 1, #s, 4 do
    local n, k = 0, 0
    for j = i, i + 3 do
      local b = s:byte(j)
      if b then
        local v = VAL[b]
        if not v then return nil end
        n, k = n + v * 64 ^ (3 - (j - i)), k + 1
      end
    end
    out[#out + 1] = string.char(floor(n / 65536) % 256)
    if k > 2 then out[#out + 1] = string.char(floor(n / 256) % 256) end
    if k > 3 then out[#out + 1] = string.char(n % 256) end
  end
  return table.concat(out)
end
local function sum(s)
  local a, b = 1, 0
  for i = 1, #s do a = (a + s:byte(i)) % 65521; b = (b + a) % 65521 end
  return ("%04x%04x"):format(b, a)
end
-- the settings, the answers and the look; the only name in it is the profile's own (a character's, when you never gave it another), no gold,
-- nothing about what you did
function PF.Export(p)
  if p == PF.Cur() then PF.Save() end
  local d = PF.CleanData(p.data)
  local out = {}
  write({ name = p.name, prefs = d.prefs, setup = d.setup, look = PF.PackLook() }, out)
  local s = encode(table.concat(out))
  return HEAD .. PF.VERSION .. ":" .. s .. ":" .. sum(s)
end
-- { name, data, look (or nil) } of a text; nil and why. Nothing is changed yet
function PF.Read(text)
  text = type(text) == "string" and text:gsub("%s+", "") or ""
  if text == "" then return nil end
  if #text > PF.LONG then return nil, L["That's no profile of Questicus."] end
  local v, rest = text:match(HEAD .. "(%d+):(.*)$")
  if not v then return nil, L["That's no profile of Questicus."] end
  if tonumber(v) > PF.VERSION then return nil, L["It was made with a newer Questicus. Update yours first."] end
  local s, k = rest:match("^([%w%+/]+):(%x%x%x%x%x%x%x%x)")
  if not s or sum(s) ~= k:lower() then return nil, L["A part of the text is missing. Copy all of it, from QCP to the end."] end
  local raw = decode(s)
  local ok, t = pcall(function() local x, e = read(raw, 1, 0, { n = 6000 }); return e == #raw + 1 and x or nil end)
  if not raw or not ok or type(t) ~= "table" or type(t.prefs) ~= "table" then return nil, L["That's no profile of Questicus."] end
  local name = PF.Clean(t.name)
  return { name = name ~= "" and name or L["My profile"], data = PF.CleanData(t), look = cleanLook(t.look) }
end
-- always a new one: none of yours is written over. use: this character plays it; withLook: its look for all characters. Returns it
function PF.Import(r, use, withLook)
  if use and P.Syncing() then Q:Print(L("You follow %s's route - stop following first (/qc sync).", P.sync and P.sync.leader or "?")) return nil end
  local p = add(r.name, copy(r.data))
  if not p then PF.Full() return nil end
  if withLook and r.look then PF.UseLook(r.look) end
  if use then PF.Use(p.id) elseif withLook and r.look then SU.Show() end
  Q:Send("QC_SETUP")
  return p
end

-- ------------------------------------------------------------------ the windows
function PF.ShowExport(p) Q.Way.ShowText(L("%s: press Ctrl+C to copy it", p.name), PF.Export(p)) end
local win
local function paint()
  local r, why = PF.Read(win.eb:GetText())
  win.found = r or false
  if r then
    local n, all = Q.RouteTiles.Count(r.data.prefs)
    local t = { r.name, L("%d of %d things on its route, order: %s", n, all, Q.RouteTiles.Order(r.data.prefs)) }
    local a, h = r.data.prefs.autoAccept, r.data.prefs.autoTurnIn
    t[#t + 1] = a and h and L["Takes and hands in quests by itself"] or h and L["Hands in quests by itself"] or a and L["Takes quests by itself"] or L["Takes and hands in nothing by itself"]
    win.says:SetText(table.concat(t, "\n"))
    win.says:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
  else
    win.says:SetText(why or L["Paste the text here with Ctrl+V. It's added as a new profile, none of yours is written over."])
    local c = why and T.c.bad or T.c.dim
    win.says:SetTextColor(c[1], c[2], c[3])
  end
  win.look:SetShown(r ~= nil and r.look ~= nil)
  for _, b in ipairs({ win.use, win.add }) do b:SetEnabled(r ~= nil); b:SetAlpha(r and 1 or 0.4) end
end
local function take(use)
  local r = win.found
  if not r then return end
  local p = PF.Import(r, use, win.withLook and r.look ~= nil)
  if not p then return end
  win:Hide()
  local s = use and L("This character plays \"%s\" now.", p.name) or L("\"%s\" is in your list now.", p.name)
  if not Q.Hub.Say(s) then Q:Print(s) end
end
function PF.ShowImport()
  if not win then
    win = T.Window("QuesticusProfileImport", 480, 340, "Import a profile", nil)
    win:Hide()
    win:SetFrameStrata("DIALOG")
    local sf = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 14, -36)
    sf:SetPoint("BOTTOMRIGHT", -34, 142)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFont(T.FONT, 11, "")
    eb:SetWidth(424)
    eb:SetMaxLetters(PF.LONG + 5000)
    eb:SetScript("OnEscapePressed", function() win:Hide() end)
    -- (a paste can come in many pieces: read once it's there)
    eb:SetScript("OnTextChanged", function() Q.Throttle("profilepaste", 0.15, function() if win:IsShown() then paint() end end) end)
    sf:SetScrollChild(eb)
    local field = CreateFrame("Frame", nil, win)
    field:SetPoint("TOPLEFT", sf, -6, 6); field:SetPoint("BOTTOMRIGHT", sf, 4, -6)
    field:SetFrameLevel(math.max(1, sf:GetFrameLevel() - 1))
    T.RFill(field, { 0, 0, 0, 0.35 }, 4); T.Border(field, T.c.line, 4)
    sf:EnableMouse(true)
    sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
    win.eb = eb
    win.says = T.Text(win, 13, T.c.dim)
    win.says:SetJustifyH("LEFT"); win.says:SetJustifyV("TOP"); win.says:SetWordWrap(true)
    win.says:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 16, 132); win.says:SetWidth(448); win.says:SetHeight(54)
    win.look = T.Check(win, "Its look, map and guide window too (for all your characters)", function() return win.withLook end, function(v) win.withLook = v end,
      "Theme, colours, sizes, what is on the map, where the page icons are. Replaces yours on every character.")
    win.look:SetPoint("BOTTOMLEFT", 16, 50); win.look:SetWidth(448)
    win.use = T.Button(win, "Add it and use it here", 200, 26); win.use:SetPoint("BOTTOMRIGHT", -14, 14)
    win.use:SetScript("OnClick", function() take(true) end)
    win.add = T.Button(win, "Only add it", 130, 26); win.add:SetPoint("RIGHT", win.use, "LEFT", -8, 0)
    win.add:SetScript("OnClick", function() take(false) end)
    local no = T.Button(win, "Cancel", 90, 26); no:SetPoint("BOTTOMLEFT", 14, 14)
    no:SetScript("OnClick", function() win:Hide() end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusProfileImport") end
  end
  win.withLook = false
  win.look:Refresh()
  win.eb:SetText("")
  win:Show()
  if win.Raise then win:Raise() end
  paint()
  win.eb:SetFocus()
end
function PF.ImportWindow() return win end

Q:Command("profile", "your profiles: /qc profile <name> plays that one on this character", function(arg)
  arg = PF.Clean(arg or ""):lower()
  if not plays() then Q:Print(L["Type /qc setup when you want to start."]) return end
  for _, p in ipairs(cfg().list) do if arg ~= "" and p.name:lower() == arg then PF.Use(p.id) return end end
  if arg ~= "" then Q:Print(L("There's no profile called \"%s\".", arg)) end
  Q.Hub.Show("mode")
end)
