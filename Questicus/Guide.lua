-- Questicus guide window: the current step big and clear, the next few steps below, and the
-- quest objectives with live progress. The arrow and the map pins follow the current step.
local Q = Questicus
local T, D, QS, P = Q.T, Q.Data, Q.Quests, Q.Planner
local L = Q.L
local GD = {}
Q.Guide = GD
GD.FOLD_LINES, GD.FOLD_H = 4, 60     -- a long step shows this many lines of its objectives until opened

local WIDTH = 330
local ICON = {
  accept = "Interface\\GossipFrame\\AvailableQuestIcon",
  turnin = "Interface\\GossipFrame\\ActiveQuestIcon",
  kill = "Interface\\Icons\\Ability_DualWield",
  loot = "Interface\\Icons\\INV_Misc_Bag_08",
  use = "Interface\\Icons\\INV_Misc_Gear_01",
  explore = "Interface\\Icons\\INV_Misc_Map_01",
  buy = "Interface\\Icons\\INV_Misc_Coin_02",
  talk = "Interface\\GossipFrame\\GossipGossipIcon",
  fly = "Interface\\Icons\\Ability_Mount_Wyvern_01",
  hearth = "Interface\\Icons\\INV_Misc_Rune_01",
  fp = "Interface\\Icons\\INV_Misc_Map02",
  boat = "Interface\\Icons\\INV_Misc_Spyglass_03",
  zeppelin = "Interface\\Icons\\INV_Misc_Spyglass_03",
}
GD.ICON = ICON
local gold, white, dim, good = T.HEX.gold, T.HEX.white, T.HEX.dim, T.HEX.good
local VIOLET = "c08cff"                    -- a dungeon: its name
local function c(hex, s) return "|cff" .. hex .. s .. "|r" end

local frame, cur, rows = nil, nil, {}
GD.focus = 1

-- ------------------------------------------------------------------ text
local function itemText(id)
  local name, link = Q.GetItemInfo(id)
  if link then return link end
  return c(gold, "[" .. (name or D:Name("i" .. id)) .. "]")
end

-- the dungeon a step takes you into (a "Do ... in <dungeon>" step), or nil
-- the escort quest a step is about (accepting it, or doing it), or nil
function GD.EscortOf(s)
  if not s or (s.type ~= "accept" and s.type ~= "complete") then return nil end
  for _, id in ipairs(s.quests or {}) do
    if P.Kind and P.Kind(id) == "escort" then return id end
  end
end
function GD.DungeonOf(s)
  if s and s.run then return s.run.area or 0, s.run.name end      -- (a step of the run itself, Run.lua)
  if not (s and s.type == "complete") then return end
  for _, id in ipairs(s.quests or {}) do
    local m = P.Meta(id)
    if m and m.dungeon then return m.dungeon, m.dungeonName end
  end
end
GD.ESCORT_ICON = "Interface\\Icons\\Spell_Holy_SealOfProtection"   -- a shield: someone to protect
-- what a step sends you for right now: "kill", "loot", "use", "explore", "buy", "accept", "turnin" ... - the icon on the maps, in the guide
-- and on the arrow (user 2026-12-24: "the pin in routes should change based on what we are being routed to, kills, loot, objects, quests")
function GD.WhatKind(s)
  if not s then return nil end
  if s.type == "task" then return s.task and s.task.icon or "loot" end
  if s.type == "prep" then return "kill" end
  if s.type ~= "complete" then return s.type end
  -- (the spot the arrow leads to decides; else the first thing still open)
  local of = GD.targetOf
  local id, li
  if of and of.id and of.li and P.steps and P.steps[GD.focus] == s then
    -- (it may still be the step's before)
    for _, part in ipairs(s.parts or {}) do
      if part.id == of.id then for _, l in ipairs(part.lines or {}) do if l == of.li then id, li = of.id, of.li end end end
    end
  end
  if not id then
    for _, part in ipairs(s.parts or {}) do
      local m, e = P.Meta(part.id), QS.log[part.id]
      if m and not (e and e.complete) then
        local live = e and P.OpenLines(part.id, m)
        for _, l in ipairs(part.lines or {}) do if not live or live[l] then id, li = part.id, l; break end end
      end
      if id then break end
    end
  end
  local q = id or (s.quests or {})[1]
  local m = q and P.Meta(q)
  local l = m and m.lines and m.lines[li or 1]
  return l and l.kind or "kill"
end
local function W_KEY(s) return (s.type or "") .. ":" .. table.concat(s.quests or {}, ",") .. ":" .. tostring(s.key or "") end
local function stepIcon(s)
  if s.run and s.task.tex then return s.task.tex end
  if GD.DungeonOf(s) then return Q.MEDIA .. "i_dungeon" end
  if GD.EscortOf(s) then return GD.ESCORT_ICON end
  if s.type == "complete" then return ICON[GD.WhatKind(s)] or ICON.kill end
  if s.type == "boat" then return ICON[s.kind or "boat"] or ICON.boat end
  if s.type == "prep" then return ICON.kill end
  if s.type == "task" then return (s.task and (s.task.tex or ICON[s.task.icon or "loot"])) or ICON.loot end
  return ICON[s.type] or ICON.accept
end
GD.StepIcon = function(s) return s and stepIcon(s) or nil end

-- plain: a dungeon without how many of its quests are done
function GD.StepText(s, short, plain)
  if s.type == "accept" and s.startItem then
    return L("Use %s to start %s", itemText(s.startItem), c(gold, s.title))
  elseif s.type == "accept" then
    return short and L("Accept %s", c(gold, s.title)) or L("Accept %s from %s", c(gold, s.title), c(white, s.npc))
  elseif s.type == "turnin" then
    return short and L("Turn in %s", c(gold, s.title)) or L("Turn in %s to %s", c(gold, s.title), c(white, s.npc))
  elseif s.type == "buy" then
    return L("Buy %s from %s", itemText(s.item), c(white, s.npc)) .. c(good, "  " .. Q.Gear.Points(s.gain))
  elseif s.type == "fly" then
    return short and L("Fly to %s", c(gold, s.to.name)) or L("Fly to %s from %s", c(gold, s.to.name), c(white, s.from.name))
  elseif s.type == "hearth" then
    return L("Hearth to %s", c(gold, (s.to and s.to.name) or L["your inn"]))
  elseif s.type == "fp" then
    return L("Get the flight path at %s", c(gold, s.node.name))
  elseif s.type == "explore" then
    return L("Explore %s", c(gold, s.area and s.area.name or L["this area"]))
  elseif s.type == "prep" then
    return c(gold, L["Before the dungeon: "]) .. (s.prep and L[s.prep.text or ""] or "")
  elseif s.type == "task" then
    return (s.task and s.task.text) or ""
  elseif s.type == "boat" then
    local what = ({ boat = L["boat"], zeppelin = L["zeppelin"], tram = L["tram"] })[s.kind or "boat"] or L[s.kind or "boat"]
    local to = c(gold, s.toName and L[s.toName] or L["the other continent"])
    return short and L("Take the %s to %s", what, to)
      or L("Take the %s to %s - at %s", what, to, c(white, s.from and s.from.place and L[s.from.place] or L["the docks"]))
  elseif s.type == "complete" then
    local t = {}
    for i, title in ipairs(s.titles or {}) do
      -- a quest done in parts: say which part this step is for
      local q = s.quests and s.quests[i]
      local part = s.partText and q and s.partText[q]
      local m = q and P.Meta(q)
      local whole = m and m.lines and part and #m.lines <= 1
      local tl = (q and QS:Info(q) and QS:Info(q).title) or title
      t[#t + 1] = c(gold, tl) .. ((part and part ~= "" and not whole and (s.partial or #s.quests > 1)) and c(dim, " (" .. part .. ")") or "")
    end
    -- a dungeon run: the dungeon is the step (the quests are listed under it)
    if s.dungeon and not short then
      if plain then return L("Run %s", c(VIOLET, s.dungeon)) end
      local done = 0
      for _, id in ipairs(s.quests) do
        local e = QS.log[id]
        if (e and e.complete) or (QS.IsDone and QS:IsDone(id)) then done = done + 1 end
      end
      return L("Run %s", c(VIOLET, s.dungeon)) .. c(dim, "   " .. L("%d/%d quests done", done, #s.quests))
    end
    return L("Do %s", table.concat(t, ", ")) .. (s.dungeon and c(T.HEX.bad, " " .. L("in %s", s.dungeon)) or "")
  end
  return s.type
end

-- what the quest itself says to do: the line under its title in the quest log ("Use the Holy Water
-- on the corrupted Moonwell"), from the game for quests in your log, else what was recorded when you
-- (or anyone, through ForeverDB) read it at the quest giver. Cached per quest.
local howCache = {}
Q:On("QUEST_ACCEPTED", function(a, b) local id = b or a; if id then howCache[id] = nil end end)
function GD.HowText(id)
  local h = howCache[id]
  if h ~= nil then return h or nil end
  local txt
  local idx = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
  if idx and GetQuestLogQuestText then
    local ok, _, obj = pcall(GetQuestLogQuestText, idx)
    if ok and type(obj) == "string" and not Q.Secret(obj) and obj ~= "" then txt = obj end
  end
  if not txt then
    local rec = (QuesticusCollect and QuesticusCollect.qinfo and QuesticusCollect.qinfo[id]) or (D.db and D.db.qinfo and D.db.qinfo[id])
    if rec and type(rec.o) == "string" and rec.o ~= "" then txt = rec.o end
  end
  if txt then txt = txt:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "") end
  -- not cached until the game has it (the log's text loads a moment after accepting)
  if txt or not idx then howCache[id] = txt or false end
  return txt
end

-- ------------------------------------------------------------------ what to do for a quest, in one line
-- (user 2026-12-26, The Damned +1: "Thats not tell me how, its telling me what the quest giver needs ... How should be Follow the arrow to quest
-- location then under it say KIll duskbats and scavengers till you collect all items, there is also no instruction of what the +1 means or why the
-- rattlecage skeletons are there or what to do with them"). Made from what the database knows: which mobs drop it, what to kill, use, buy. The
-- quest's own words are kept where only they say it ("Place Nimboya's Laden Pike at ..."), without the walk back: that's the next step.
do
  -- (English words; another language: by the kinds of the objectives alone)
  local KILL = { "kill", "slay", "destroy", "defeat", "eliminate", "hunt", "exterminate", "assassinate", "murder", "execute", "dispatch", "vanquish",
    "take down", "take out", "thin", "cull", "put an end", "put down", "wipe out", "rid ", "end the", "bring down", "fight", "clear", "avenge", "death of", "the head", "best " }
  -- (only where it's told to you: "Use the ...", "... and place it", "wants you to free" - not "Captain of the Guard", "a set of")
  local DO = { "use", "using", "insert", "douse", "place", "plant", "free", "sit", "wait", "escort", "protect", "defend", "light", "burn", "drink", "eat", "wear", "disguise",
    "activate", "summon", "capture", "rescue", "release", "extinguish", "cleanse", "purify", "fill", "tame", "throw", "toss", "attach", "bury", "touch",
    "ring", "read", "sabotage", "blow", "shoot", "ride", "fly", "test", "duel", "dance", "salute", "open", "close", "shut", "disable", "set", "dispel",
    "combine", "examine", "inspect", "study", "search", "seek", "investigate", "scout", "explore", "discover", "locate", "follow", "help", "assist", "aid",
    "interrogate", "question", "beat", "challenge", "survive", "lure", "trap", "catch", "fish", "cook", "craft", "create", "forge", "brew", "smelt",
    "enchant", "mine", "skin", "cast", "heal", "cure", "revive", "resurrect", "bless", "pray", "kneel", "show", "convince", "persuade", "play",
    "draw", "dip", "pour", "spread", "scatter", "sprinkle", "hang", "raise", "lower", "pull", "push", "turn on", "turn off", "launch", "strike",
    "break", "smash", "poison", "mark", "tag", "measure", "swim", "dive", "climb", "jump", "enter", "reach", "talk", "speak", "listen", "fulfill", "claim",
    "wave", "bow", "cheer", "watch", "guard", "chase", "steal", "pickpocket", "unlock", "fix", "repair", "feed", "sacrifice", "travel", "venture",
    "conduct", "perform", "win", "race", "learn", "equip", "stand", "remain", "stay", "seal", "banish", "subdue", "destroy the", "gather information", "confront" }
  local LEAD = { ["and"] = true, ["to"] = true, ["then"] = true, ["you"] = true, ["must"] = true, ["should"] = true, ["by"] = true, ["or"] = true, ["also"] = true }
  -- (the text as written: "to guard" is told, "to Guard Berton" is a name; what you get for it, or could, isn't what to do)
  local function told(full)
    full = full:gsub(" in order to .-([%.!])", "%1"):gsub(" if you .-([%.!])", "%1"):gsub(" so that .-([%.!])", "%1"):gsub(" to learn .-([%.!])", "%1")
    local t = full:lower()
    for _, w in ipairs(DO) do
      local s = 1
      while true do
        local a, b = t:find(w, s, true)
        if not a then break end
        if not t:sub(b + 1, b + 1):find("[%a']") then
          local before = t:sub(1, a - 1)
          if before == "" or before:find("[%.!%?,;:]%s+$") or LEAD[before:match("(%a+) $") or ""] and full:sub(a, a):find("%l") then return true end
        end
        s = b + 1
      end
    end
    return false
  end
  local function hit(t, list)
    for _, w in ipairs(list) do
      local s = 1
      while true do
        local a, b = t:find(w, s, true)
        if not a then break end
        if not t:sub(a - 1, a - 1):find("%a") and (w:sub(-1) == " " or not t:sub(b + 1, b + 1):find("[%a']")) then return true end
        s = b + 1
      end
    end
    return false
  end
  -- (the walk back to the one who hands it out isn't part of doing it)
  local BACK = { "^return ", "^then return", "^report ", "^then report", "^go back", "^once .-return ", "^once .-report ", "^when .-return ", "^when .-report ", "^after .-return ",
    "^after .-report ", "^if .-return to ", "^bring .-when ", "^speak with .-when ", "^this writ must", "^you should also", "^you must return", "^you should return", "^you will then", "^should you ", "^upon .-return ", "^upon .-report " }
  local TAIL = { ", and then return .*$", ", then return .*$", " and then return .*$", ", and return to .*$", " and return to .*$", " then return to .*$", ", return to .*$",
    ", and then report .*$", ", then report .*$", " and then report .*$", " and report .*$", ", and then speak .*$", ", then speak .*$", ", and then bring .*$", ", then bring .*$",
    ", and then go back .*$", ", then go back .*$", ", then take .*$" }
  function GD.WithoutBack(t)
    local out = {}
    -- (a full stop ends a sentence, one after "J" or "Mr" doesn't)
    local s = t:gsub("(%f[%a][A-Z])%. ", "%1\1 "):gsub("(%f[%a][MD]rs?)%. ", "%1\1 "):gsub("%.%.%.", "\2")
    for one in (s .. " "):gmatch("(.-[%.!%?]+[\"']?) ") do out[#out + 1] = one end
    local rest = (s .. " "):gsub(".-[%.!%?]+[\"']? ", ""):gsub("%s+$", "")
    if rest ~= "" then out[#out + 1] = rest end
    local keep = {}
    for _, one in ipairs(out) do
      local low, back = one:gsub("^%s+", ""):lower(), false
      for _, p in ipairs(BACK) do if low:find(p) then back = true break end end
      if not back then
        for _, p in ipairs(TAIL) do
          local at = one:lower():find(p)
          -- (", and then bring Nataka Longhorn 2 Bloodbelly fish": those are still to get)
          if at and at > 8 and not (p:find("bring") and one:sub(at):find("%d")) then one = one:sub(1, at - 1) .. "."; break end
        end
        keep[#keep + 1] = one
      end
    end
    local r = table.concat(keep, " "):gsub("[,;:%s]+%.$", "."):gsub("\1", "."):gsub("\2", "...")
    return r ~= "" and r or t
  end
  -- "Rattlecage Skeleton" -> "Rattlecage Skeletons" (English)
  local SAME = { shaman = true, undead = true, dead = true, naga = true, ursa = true, fish = true, sheep = true, tauren = true, draenei = true, highborne = true,
    scourge = true, kaldorei = true, moonkin = true, debris = true, brood = true, elite = true, elves = true, dwarves = true, men = true, wolves = true, quilboar = true, murlocs = true, spawn = true, forsaken = true }
  function GD.Plural(n)
    if not D.ENGLISH or n == "" then return n end
    local head, rest = n:match("^(.-)( of .+)$")
    if not head then head, rest = n:match("^(.-)( %(.+%))$") end
    if not head then head, rest = n, "" end
    local last = (head:match("([%a']+)$") or ""):lower()
    if last == "" or SAME[last] then return n end
    if last:find("[^s]s$") and not last:find("[ui]s$") then return n end        -- (one already: "Crates")
    if last:find("man$") and last ~= "human" and last ~= "talisman" then head = head:sub(1, -3) .. "en"
    elseif last:find("wolf$") then head = head:sub(1, -2) .. "ves"
    elseif last == "dwarf" or last == "elf" or last == "thief" then head = head:sub(1, -2) .. "ves"
    elseif last:find("[^aeiou]y$") then head = head:sub(1, -2) .. "ies"
    elseif last:find("arch$") then head = head .. "s"
    elseif last:find("s$") or last:find("x$") or last:find("ch$") or last:find("sh$") or last:find("z$") then head = head .. "es"
    else head = head .. "s" end
    return head .. rest
  end
  function GD.And(t)
    if #t == 0 then return "" end
    if #t == 1 then return t[1] end
    return L("%s and %s", table.concat(t, ", ", 1, #t - 1), t[#t])
  end
  -- one of its kind: named mobs keep their name as it is (what: the thing it drops, "Head of Baron Vardus")
  local TITLES = { Baron = true, Baroness = true, Lord = true, Lady = true, Captain = true, General = true, King = true, Queen = true, Prince = true, Princess = true, High = true,
    Overlord = true, Chief = true, Chieftain = true, Archmage = true, Commander = true, Lieutenant = true, Foreman = true, Warlord = true, Duke = true, Emperor = true, Highlord = true }
  -- (a last word many creatures share is a kind - Bat, Forager -, one hardly any other has is a name - Grimlok)
  local lastN, lastOf
  local function kinds(name)
    if lastOf ~= D.db.npc then
      lastN, lastOf = {}, D.db.npc
      for _, n in pairs(D.db.npc) do
        local w = type(n[1]) == "string" and n[1]:match("(%S+)$")
        if w then lastN[w] = (lastN[w] or 0) + 1 end
      end
    end
    return lastN[name:match("(%S+)$") or ""] or 0
  end
  local function only(key, what)
    local n, name = #(D:Points(key) or {}), D:EName(key) or ""
    if type(what) == "string" and name ~= "" and what:find(name, 1, true) or name:find("%l the %u") or n <= 1 then return true end
    if n <= 6 and TITLES[name:match("^%a+") or ""] then return true end
    local k = kinds(name)
    return n <= 3 and k < 8 or n <= 12 and k < 3
  end
  -- mobs that share the end of their name are called by it: Young Scavenger, Ragged Scavenger -> Scavenger
  local function shared(names)
    if #names < 2 or not D.ENGLISH then return nil end
    local w = {}
    for x in names[1]:gmatch("%S+") do w[#w + 1] = x end
    for from = 1, #w do
      local tail = table.concat(w, " ", from)
      local all = true
      for _, n in ipairs(names) do if n ~= tail and n:sub(-#tail - 1) ~= " " .. tail then all = false break end end
      if all then return tail end
    end
  end
  -- (your own side's people aren't killed for it)
  local function friendly(key)
    local f = key:sub(1, 1) == "c" and D:Faction(tonumber(key:sub(2)))
    local mine = Q.player.faction                -- ("A" / "H")
    return f ~= nil and f ~= false and f == mine                 -- ("AH": neutral ones too, wolves and bats)
  end
  local function sources(l)
    local out = {}
    for _, k in ipairs(#(l.srcs or {}) > 0 and l.srcs or { l.from }) do
      if not friendly(k) and not (D:EName(k) or ""):find("Target Dummy", 1, true) then out[#out + 1] = k end
    end
    return out
  end
  local function mobs(keys, what)
    local list, names, seen = {}, {}, {}
    for i, k in ipairs(keys) do
      local n = D:Name(k)
      -- (one the database has no name for yet: left out)
      if n and n ~= "" and not n:find("^NPC %d+$") and not seen[n] then
        seen[n] = true
        list[#list + 1] = { n = n, at = i, spots = #(D:Points(k) or {}), one = only(k, what) }
      end
    end
    -- (the likeliest first, then those there are most of; with enough of them the odd single one isn't worth naming)
    table.sort(list, function(a, b) if (a.at == 1) ~= (b.at == 1) then return a.at == 1 end; if a.spots ~= b.spots then return a.spots > b.spots end; return a.at < b.at end)
    local many = 0
    for _, e in ipairs(list) do if e.spots > 3 then many = many + 1 end end
    if many >= 2 then for i = #list, 1, -1 do if list[i].spots <= 3 then table.remove(list, i) end end end
    for i, e in ipairs(list) do names[i] = e.n end
    local s = shared(names)
    if s then return { GD.Plural(s) } end
    for i, e in ipairs(list) do names[i] = e.one and e.n or GD.Plural(e.n) end
    return names
  end
  local function add(t, x) for _, v in ipairs(t) do if v == x then return end end; t[#t + 1] = x end
  local function put(t, who, what)                 -- (by where it comes from)
    for _, g in ipairs(t) do if g.who == who then add(g, what) return end end
    t[#t + 1] = { who = who, what }
  end
  -- (by hand, where neither the quest's words nor its objectives say it: what's used on the mobs - an item, or the parts you were given - and
  -- what is done with what they drop)
  GD.TOOL = { [592] = 3912, [4512] = "parts", [4513] = "parts" }
  GD.THEN = { [5206] = { 13156, 13157 } }
  -- anyone makes, buys or finds it: more kinds drop it than can be named, or a customer ordered it
  function GD.Bought(l, m)
    local it = D:Item(tonumber(l.key:sub(2)))
    local class = it and it[5]
    if class ~= 0 and class ~= 5 and class ~= 7 then return false end
    return #(l.srcs or {}) > 15 or (m.info and m.info.etitle or ""):find("Craftsman's Writ", 1, true) ~= nil
  end
  -- (the quests above whose own words say it, as judged by their English text in ForeverDB, for the other languages and for quests whose text isn't
  -- known yet: the steps from one quest id to the next. Made again with each larger change of the rules - "claude/everarrow-notes-r123")
  GD.OWN_IDS = {}
  do
    local id = 0
    for step in (
      "10 15 30 7 14 22 57 16 10 33 5 52 2 14 3 19 29 10 17 34 10 8 17 1 17 46 5 13 16 9 12 5 9 23 21 22 15 6 2 4 5 1 1 29 21 14 4 11 8 4 2 26 7 16 3 24 13 " ..
      "14 2 26 7 2 1 4 5 1 4 6 4 4 4 1 4 6 1 8 4 6 13 7 9 2 1 7 1 13 6 16 8 33 1 6 3 1 35 1 14 1 31 1 48 1 27 16 5 3 51 69 42 5 7 1 31 79 2 19 1 77 1 29 113 " ..
      "278 40 20 63 2 75 223 19 41 80 40 61 2 11 10 2 17 17 42 2 3 31 47 3 3 4 6 2 7 3 8 7 23 2 1 128 1 1 1 1 14 180 46 7 3 5 59 8 4 10 57 8 40 33 1 23 3 10 " ..
      "2 2 59 1 83 1 16 20 3 20 38 19 4 1 2 3 12 38 20 19 2 2 17 1 1 37 20 1 39 11 14 39 39 21 16 1 3 20 1 1 1 2 2 1 1 48 20 79 50 14 1 95 1 99 28 5 1 8 19 " ..
      "1 7 1 40 1 10 20 20 4 1 34 3 17 20 25 5 1 1 1 77 12 1 3 1 13 7 8 1 1 4 24 1 14 2 1 1 1 2 3 4 1 1 6 2 1 1 36 8 2 3 3 3 3 4 2 2 2 8 2 2 4 12 19 23 1 15 " ..
      "20 1 1 1 37 1 2 2 55 20 5 36 2 3 6 2 2 4 3 2 1 17 17 20 40 3 1 23 2 63 8 2 4 15 19 20 20 1 19 24 3 15 38 2 40 1 78 2 1 16 91 1 10 3 15 2 22 2 194 22 " ..
      "18 60 1 22 19 20 1 22 3 2 12 2 17 5 14 1 2 3 1 13 20 143 177 2 18 2 24 2 12 2 1 2 21 14 1 19 1 20 2 17 1 19 1 39 80 1 19 1 59 1 1 1 1 1 15 1 1 18 1 " ..
      "39 20 20 1 122 18 103 63 1 51 1 2 19 9 1 1 1 1 1 10 1 1 19 14 1 1 1 1 2 1 1 151 1 24 15 3 1 30 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 95 1 1 1 17 5 1 1 1 " ..
      "3 1 1 1 4 2 3 2 1 3 38 1 1 1 1 1 1 1 7 1 1 1 1 1 1 1 1 8 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 18 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 1 4 13 " ..
      "21 17 3 1 5 12 15 1 1 1 1 1 9 24 1 1 12 20 14 67 42 2 4 1 1 1 1 1 6 16 8 1 1 1 1 1 1 1 1 2 7 80 1 15 20 1 20 4 38 1 1 1 20 1 1 1 23 126 24 13 1 2 1 1 " ..
      "1 1 1 1 1 2 1 3 1 1 1 1 2 1 1 1 1 1 1 5 2 8 1 1 1 1 1 1 1 32 1 1 1 1 1 54 48 1 18 33 3 242 1 66495 80 2590 412 2491 1 1 4 1 46 1 1 1 28 3 13 1 1 2 1 " ..
      "1 16 1 1 1 1 1 5 3 2 1 2342 2372 28 54 129 16 1 1 2199 25 15 175 2269 3 48 20 40 2 75 66 21 662 308 11 66 53 22 136 11 3 1 13 4 114 20 389 94 60 224 " ..
      "302 71 6 2 662 188 1 1 2 64 23 24 12 133 54 3 23 87 26 50 51 22 5 12 29 3 66 40 73 33 13 1 1 1 3 5 1 1 1 1 17 26 37 102 91 2 3 55 1 2 209 1 1 1 1 18 " ..
      "3 5 21 3 3 110 54 157 7 5 3 20 1 27 1 28 96 1 17 6 6 3 1 18 42 28 35 4 115 39 5 93 80 221 7 8 1 1 1 1 1 1 1 1 1 7 1 1 1 1 1 1 1 1 1 1 2 1 1 1 1 1 1 1 " ..
      "1 1 1 1 1 1 1 1 1 1 2 2 1 1 1 1 1 1 1 1 1 1 1 1 1 98 8 28 71 50 31 1 4 58 9 6 61 3 28 7 6 457 2 2 2 2 2 2 2 2 1 1 1 1 1 8 1 136 55 15 11 7 3 57 1 2 1 " ..
      "1 1 1 1 1 1 1 1 1 1 2 1 108 40 1 44 24 925 1 1 1 "):gmatch("%d+") do id = id + tonumber(step); GD.OWN_IDS[id] = true end
  end
  GD.TRADED = { [0] = true, [1] = true, [2] = true, [4] = true, [5] = true, [6] = true, [7] = true, [11] = true }
  -- the quest's own words say how, and nothing else does
  local owned = {}               -- [quest] = { its text, its data, own words or not }: asked with every repaint
  function GD.OwnWords(id, m, t)
    local c = owned[id]
    if c and c[1] == (t or "") and c[2] == m then return c[3] end
    local r = GD.JudgeWords(id, m, t)
    owned[id] = { t or "", m, r }
    return r
  end
  function GD.JudgeWords(id, m, t)
    local lines = m and m.lines or {}
    if #lines == 0 then return true end
    if GD.TOOL[id] or GD.THEN[id] then return false end
    -- (the enemy's players drop it - or, 865, the database knows only the wrong ones)
    if id == 865 or t and D.ENGLISH and t:find("[Pp]layers") then return true end
    for _, l in ipairs(lines) do
      -- (somebody of your own side: you get it from them, or do something with them)
      if l.kind == "kill" and friendly(l.key) or l.kind == "loot" and l.from and friendly(l.from) and #sources(l) == 0 then return true end
    end
    -- (another language, or a quest whose words aren't known here: as judged by its English ones)
    if not (D.ENGLISH and t) then return GD.OWN_IDS[id] == true end
    if P.Kind(id) == "escort" then for _, l in ipairs(lines) do if l.kind == "explore" then return true end end end
    local bare = GD.WithoutBack(t)
    local low = bare:lower()
    if told(bare) then return true end
    -- (something you were given for it, by name: "... with Catelyn's Blade")
    local x = D:QuestExtra(id) or {}
    local mine = x[18] and D:EName("i" .. x[18])
    local named = mine and low:find(mine:lower(), 1, true)
    if named and not low:find("^bring ") then return true end
    for _, l in ipairs(lines) do
      -- (a thing nobody knows the source of, and not one people make or sell: a quest's item, a mark, a badge)
      local it = l.kind == "loot" and not l.from and #(l.srcs or {}) == 0 and l.key and D:Item(tonumber(l.key:sub(2)))
      if it and (not GD.TRADED[it[5] or 12] or (it[1] or ""):find("Mark of Honor", 1, true)) then return true end
      if l.kind == "kill" and (l.name:find("Credit") or l.name:find("Counter") or l.name:find("Trigger") or l.name:find("Marker") or l.name:find("Bunny")) then return true end
      local from = l.from and D:EName(l.from) or l.name
      if from:find("(DND)", 1, true) or from:find("Spell Focus", 1, true) then return true end
      if l.kind == "kill" and not hit(low, KILL) then return true end
      if l.kind == "use" and (named or hit(low, KILL)) then return true end
    end
    return false
  end
  -- (live: only what's still open counts; nil: nothing left, or nothing known. s: the step - of a quest done in parts only its own part)
  function GD.Todo(id, s)
    local e = QS.log[id]
    if e and e.complete then return nil end
    local m = P.Meta(id)
    local t = GD.HowText(id)
    if GD.OwnWords(id, m, t) then return t and D.ENGLISH and GD.WithoutBack(t) or t end
    if not (m and m.lines) then return t end
    local tool = GD.TOOL[id]
    local open = P.OpenLines(id, m, tool ~= nil, true)      -- (true: a dungeon's lines too, seen from outside)
    for _, part in ipairs(s and s.parts or {}) do
      if part.id == id and part.lines and #part.lines > 0 then
        local mine
        for _, li in ipairs(part.lines) do if open[li] and m.lines[li] then mine = mine or {}; mine[li] = open[li] end end
        open = mine or open
      end
    end
    local byLine = P.MatchObjectives(id, m, e)
    local kills, from, pick, get, buy, make, use, go = {}, {}, {}, {}, {}, {}, {}, false
    local killKeys, looted, n1, first, call = {}, 0, nil, {}, {}
    for li, l in ipairs(m.lines) do
      if open[li] and tool and (l.part or l.kind == "loot") then
        -- (not killed for it: what you were given is used on them)
        if not l.part then
          local with = tool
          if tool == "parts" then for _, pl in ipairs(l.after or {}) do with = m.lines[pl].part; if m.lines[pl].forItem == tonumber(l.key:sub(2)) then break end end end
          if tonumber(with) then first[#first + 1] = L("Use %s on %s", D:Name("i" .. with), GD.And(mobs(sources(l), l.name))) end
        end
      elseif open[li] then
        -- (it comes when you use what you got first: Frostmaw to the fresh carcass)
        if l.after and (l.kind == "kill" or l.mob) then for _, pl in ipairs(l.after) do add(call, m.lines[pl].name) end end
        local o = byLine[li]
        local need = o and tonumber(o.numRequired) or nil
        if l.kind == "kill" then
          local name = l.name
          killKeys[l.key] = true
          kills[#kills + 1] = need and need > 1 and ("%d %s"):format(need, GD.Plural(name)) or (need == 1 or only(l.key)) and name or GD.Plural(name)
        elseif l.kind == "use" then add(use, l.name)
        elseif l.kind == "explore" then go = true
        elseif l.recipe then make[#make + 1] = l
        elseif l.kind == "buy" then put(buy, l.from and D:Name(l.from) or "", l.name)
        elseif l.from and l.from:sub(1, 1) == "o" and #(l.srcs or {}) == 0 then
          local who = D:Name(l.from)
          if who == l.name or who == "" then add(pick, l.name) else put(get, who, l.name) end
        elseif (l.from or #(l.srcs or {}) > 0) and not GD.Bought(l, m) and #sources(l) > 0 then
          local keys = sources(l)
          keys.what = l.name
          from[#from + 1] = keys
          looted = looted + 1
          n1 = (need == 1 or l.part) and l.name or nil
        elseif l.name ~= (m.info and m.info.title) and not (GD.THEN[id] and l.after) then add(make, l.name) end
      end
    end
    local out = first
    if #call > 0 then out[#out + 1] = L("Use %s", GD.And(call)) end
    -- (what drops it is what you kill anyway: one sentence)
    local extra = {}
    for _, keys in ipairs(from) do
      local rest = {}
      for _, k in ipairs(keys) do if not killKeys[k] then rest[#rest + 1] = k end end
      for _, x in ipairs(mobs(rest, keys.what)) do add(extra, x) end
    end
    if #kills > 0 then
      out[#out + 1] = (#from > 0 and #extra == 0) and L("Kill %s and loot them until you have all the items", GD.And(kills)) or L("Kill %s", GD.And(kills))
    end
    if #extra > 0 then
      if #extra > 4 then local cut = {}; for i = 1, 3 do cut[i] = extra[i] end; cut[4] = L["others nearby"]; extra = cut end
      out[#out + 1] = looted == 1 and n1 and L("Kill %s and loot %s", GD.And(extra), n1) or L("Kill %s until you have all the items", GD.And(extra))
    end
    if #pick > 0 then out[#out + 1] = L("Pick up %s", GD.And(pick)) end
    for _, g in ipairs(get) do out[#out + 1] = L("Get %s from %s", GD.And(g), g.who) end
    for _, g in ipairs(buy) do out[#out + 1] = g.who ~= "" and L("Buy %s from %s", GD.And(g), g.who) or L("Buy %s", GD.And(g)) end
    local trade = {}
    for _, l in ipairs(make) do
      if type(l) == "table" then out[#out + 1] = L("Buy the recipe from %s and make %s", D:Name(l.from), l.name) else trade[#trade + 1] = l end
    end
    if #trade > 0 then out[#out + 1] = L("Make, buy or trade for %s", GD.And(trade)) end
    if #use > 0 then out[#out + 1] = L("Use %s", GD.And(use)) end
    if go then out[#out + 1] = L["Go to the marked place"] end
    local last = GD.THEN[id]
    if last then out[#out + 1] = L("Use %s on %s", D:Name("i" .. last[1]), D:Name("i" .. last[2])) end
    if #out == 0 then return t end
    return table.concat(out, ". ")
  end
end

-- where an objective comes from, by its name in the quest's planning data: "(drops from Kobold
-- Vermin)", "(from Raw Windstone)", "(sold by ...)"
local function sourceHint(id, text)
  local m = P.Meta(id)
  if not (m and m.lines and type(text) == "string") then return "" end
  -- the line this objective is (by name, or by kind in another language)
  local e = QS.log[id]
  if e and e.objectives then
    local _, byObj = P.MatchObjectives(id, m, e)
    for oi, o in ipairs(e.objectives) do
      local l = o.text == text and byObj[oi] and m.lines[byObj[oi]]
      if l and l.from then
        local who = D:Name(l.from)
        if who and who ~= "" then
          if l.kind == "buy" then return c(dim, " " .. L("(sold by %s)", who)) end
          if l.recipe then return c(dim, " " .. L("(recipe from %s)", who)) end
          return c(dim, " " .. (l.from:sub(1, 1) == "o" and L("(from %s)", who) or L("(drops from %s)", who)))
        end
      end
    end
  end
  local t = text:lower()
  for _, l in ipairs(m.lines) do
    if l.name and l.from and t:find(tostring(l.name):lower(), 1, true) then
      local kind = l.from:sub(1, 1)
      local who = D:Name(l.from)
      if who and who ~= "" then
        if l.kind == "buy" then return c(dim, L[" (sold by "] .. who .. ")") end
        if l.recipe then return c(dim, " " .. L("(recipe from %s)", who)) end
        return c(dim, " " .. (kind == "o" and L("(from %s)", who) or L("(drops from %s)", who)))
      end
    end
  end
  return ""
end

-- objective lines with live progress (from the quest log when the quest is there), plus how to do
-- it: the quest's own line, the quest item to use and on what, where items come from
local objectiveLines
-- (bare: for EverArrow - what to do comes on its own there (GD.TodoLines), and says where things drop)
function GD.ObjectiveLines(s, bare) return s and objectiveLines and objectiveLines(s, bare) or {} end
-- what to do at this step: a line for each of its quests, named when there's more than one. The one the arrow is for comes first.
function GD.TodoLines(s)
  local out, left = {}, 0
  local ids, first = {}, GD.targetOf and GD.targetOf.id
  for _, id in ipairs(s.quests or {}) do if id == first then table.insert(ids, 1, id) else ids[#ids + 1] = id end end
  for _, id in ipairs(ids) do
    local t = GD.Todo(id, s)
    if t then
      if #out < 3 then out[#out + 1] = #ids > 1 and ("%s: %s"):format((QS:Info(id) or {}).title or D:Name("q" .. id), t) or t else left = left + 1 end
    end
  end
  if left > 0 then out[#out + 1] = left == 1 and L["and 1 more quest"] or L("and %d more quests", left) end
  return out
end
objectiveLines = function(s, bare)
  local out = {}
  local items = Q.QuestItem and Q.QuestItem.Items and Q.QuestItem:Items() or {}
  for _, id in ipairs(s.quests) do
    local e = QS.log[id]
    local how = not bare and GD.Todo(id, s)
    if how then
      out[#out + 1] = c(T.HEX.gold, "  " .. (#s.quests > 1 and ((QS:Info(id) or {}).title or D:Name("q" .. id)) .. ": " or L["How: "])) .. c(white, how)
    end
    -- the quest's item to use (the quest item button / its key binding)
    local item = items[id]
    if item and not (e and e.complete) then
      local key = GetBindingKey and GetBindingKey("CLICK QuesticusQuestItem:LeftButton")
      local target
      local m = P.Meta(id)
      local open = m and P.OpenLines(id, m) or {}
      for li, l in ipairs(m and m.lines or {}) do
        if open[li] and (l.kind == "kill" or l.kind == "use") and l.name and not P.Unseen(l.key) then target = l.name break end
      end
      out[#out + 1] = "  " .. (target and L("Use %s on %s", itemText(item), c(white, target)) or L("Use %s", itemText(item))) ..
        c(dim, " " .. (key and L("(quest item button or %s)", key) or L["(the quest item button)"]))
    end
    if e and e.objectives and #e.objectives > 0 then
      for _, o in ipairs(e.objectives) do
        local txt = o.text or ""
        out[#out + 1] = o.finished and c(dim, "  - " .. txt) or ("  - " .. txt .. (bare and "" or sourceHint(id, txt)))
      end
    elseif not bare then
      local m = P.Meta(id)
      for _, l in ipairs(m and m.lines or {}) do
        local verb = ({ kill = L["Kill "], loot = L["Get "], use = L["Use "], explore = "", buy = L["Buy "] })[l.kind] or ""
        local from = l.from and (c(dim, " (" .. D:Name(l.from) .. ")")) or ""
        if not P.Unseen(l.key) then out[#out + 1] = "  - " .. verb .. c(white, l.name) .. from end
      end
    end
  end
  return out
end

-- a dungeon run, tidy: each quest's name, then what's left of it on short lines (no quest text)
local function dungeonLines(s)
  local out = {}
  local items = Q.QuestItem and Q.QuestItem.Items and Q.QuestItem:Items() or {}
  for k, id in ipairs(s.quests) do
    local e = QS.log[id]
    local title = (s.titles and s.titles[k]) or (QS:Info(id) or {}).title or L("Quest %d", id)
    if k > 1 then out[#out + 1] = " " end
    out[#out + 1] = c(VIOLET, T.PicText(ICON.turnin, 12) .. " ") .. c(gold, title)
    if e and e.complete then
      out[#out + 1] = "     " .. c(good, L["done - hand it in"])
    elseif e and e.objectives and #e.objectives > 0 then
      for _, o in ipairs(e.objectives) do
        local txt = o.text or ""
        out[#out + 1] = "     " .. (o.finished and c(dim, txt) or (c(white, txt) .. sourceHint(id, txt)))
      end
    else
      local m = P.Meta(id)
      for _, l in ipairs(m and m.lines or {}) do
        local verb = ({ kill = L["Kill "], loot = L["Get "], use = L["Use "], explore = "", buy = L["Buy "] })[l.kind] or ""
        if not P.Unseen(l.key) then out[#out + 1] = "     " .. verb .. c(white, l.name) .. (l.from and c(dim, "  " .. D:Name(l.from)) or "") end
      end
    end
    local item = items[id]
    if item and not (e and e.complete) then out[#out + 1] = "     " .. c(dim, L["use "]) .. itemText(item) end
  end
  return out
end
GD.DungeonLines = dungeonLines

-- ------------------------------------------------------------------ current target
-- The point the arrow should point at: for objective steps, the nearest spot of an objective
-- that is not finished yet.
-- (the arrow, map, minimap and waypoint all ask many times a second: the answer for a "complete"
-- step is worked out at most 4 times a second, or at once when the quest log / spots change)
local tcache = {}
GD.tver = 0
Q:On("QC_QUESTS_CHANGED", function() GD.tver = GD.tver + 1 end)
Q:On("QC_PLAN_UPDATED", function() GD.tver = GD.tver + 1 end)
function GD:Target(index)
  local idx = index or GD.focus
  local s = P.steps and P.steps[idx]
  if not s then return end
  -- a run step with a hand-in / pick-up inside before the run: that NPC first (the arrow and EverArrow get
  -- that step - "Turn in ... to Maur Grimtotem")
  local first = P.FirstInside and P.FirstInside(s)
  if first then
    if idx == GD.focus then GD.targetOf = nil end
    return first.point, first
  end
  -- (a hearth is done where you stand - not where you were when the route was worked out)
  if s.type == "hearth" and s == P.steps[1] then
    local here = D:PlayerPos()
    if here and here.x and (not s.point or s.point.i ~= here.i or D.Dist(here, s.point) > 20) then s.point = { i = here.i, x = here.x, y = here.y } end
  end
  if s.type ~= "complete" then return s.point, s end
  if s.unknown then return D:QuestWaypoint(s.quests[1]) or s.point, s end
  local c = tcache[idx]
  local now = GetTime and GetTime() or 0
  if c and c.s == s and c.ver == GD.tver and now - c.t < 0.25 and not (Q.Spots and Q.Spots.dirty) then
    if idx == GD.focus then GD.targetOf = c.of end
    return c.p, s, c.of
  end
  local p1, _, of1 = GD:TargetNow(idx, s)
  c = c or {}
  tcache[idx] = c
  c.s, c.ver, c.t, c.p, c.of = s, GD.tver, now, p1, of1
  return p1, s, of1
end
-- a step in a major city no flight you know leads to: "buy a portal" (user 2026-12-23: "if you have the gold buy a port to the
-- respective city from a mage in trade chat"). The step you're on: from where you stand; a later one: from the step before it.
-- A ship or flight counts for the step it takes you to.
local TRAVEL = { boat = true, fly = true }
-- a pick-up or hand-in whose NPC stands inside a dungeon, while you're outside of it: the arrow ends at the door
function GD.InsideTip(s)
  local lib = Q.Library and Q.Library.Tip(s)
  if lib then return lib end
  local a = s and (s.type == "turnin" or s.type == "accept") and not s.run and s.npc and s.npc ~= "?" and s.point and s.point.dungeon
  local d = a and D:Dungeon(a)
  local here = d and D:PlayerPos()
  local i = here and here.i or Q.RunGuide and Q.RunGuide.inst
  if not d or i and P.SameDungeon(D.INSTANCE_AREA[i], a) then return nil end
  return L("%s is inside %s.", s.npc, d[1])
end
local function endOf(s) return s and ((TRAVEL[s.type] or s.type == "hearth") and s.to or s.point) end
function GD.PortTip(s, i)
  if not (s and Q.Flight and Q.Flight.Port) or s.run or s.type == "hearth" then return nil end
  if not i then for k, x in ipairs(P.steps or {}) do if x == s then i = k break end end end
  local first = i == nil or i == GD.focus or i == 1
  local now = GetTime and GetTime() or 0
  -- (asked with every repaint: looked at again every few seconds)
  local k = s.portTip
  if k and k.v == Q.Flight.version and k.first == first and now - k.t < 4 then return k.text or nil end
  local text
  -- (in the air you're on your way already)
  if not (first and Q.Flight.InFlight and Q.Flight:InFlight()) then
    local here
    if first then here = D:PlayerPos() else here = endOf(P.steps[i - 1]) end
    local go, n = s, i
    while go and TRAVEL[go.type] and n do n = n + 1; go = P.steps[n] end
    local to = go and go.type ~= "hearth" and not go.run and go.point
    -- (beside its ship already: that one is free)
    local dock = s.type == "boat" and endOf({ point = s.point or s.from })
    if dock and here and dock.x and dock.i == here.i and D.Dist(here, dock) < Q.Flight.PORT_FAR then here = nil end
    local port = here and to and Q.Flight:Port(here, to)
    if port then
      text = port.own and L("No flight to %s: teleport there yourself.", port.name)
        or L("No flight to %s: if you have the gold, buy a portal from a mage in trade chat.", port.name)
    end
  end
  s.portTip = { v = Q.Flight.version, first = first, t = now, text = text or false }
  return text
end
function GD:TargetNow(index, s)
  local here = D:PlayerPos()
  -- only objectives that aren't finished: the arrow moves on to the next one by itself
  -- remember which quest / objective the chosen spot belongs to (the arrow names that one)
  local pts, of = {}, {}
  local entries = P.StepPoints(s)
  for _, e in ipairs(entries) do pts[#pts + 1] = e.p; of[e.p] = e end
  if #pts == 0 then return s.point, s end
  local best
  -- the arrow's step: closest open spot leaning toward the next step, spots just used / found empty
  -- left alone until they respawn (Spots.lua)
  if Q.Spots and (index == nil or index == GD.focus) then
    -- (the arrow asks every frame: choose at most 4 times a second, unless a spot changed)
    local now = GetTime()
    local c = GD.spotPick
    if c and c.s == s and now - c.t < 0.25 and not Q.Spots.dirty and of[c.p] then
      best = c.p
    else
      Q.Spots.entries = entries
      -- a mob for this step in view: don't point at a marker somewhere else - the spot of that mob
      -- nearest to you (the arrow says it's right there when it's close)
      local vis, close
      if Q.Spots.Visible then vis, close = Q.Spots.Visible(entries) end
      GD.inView = vis and { src = vis, close = close } or nil
      local pick
      if vis and here then
        local bd
        for _, e in ipairs(entries) do
          if Q.Spots.Source(e.p) == vis and e.p.i == here.i then
            local d = D.Dist(here, e.p)
            if not bd or d < bd then pick, bd = e, d end
          end
        end
        -- no known spawn of it anywhere near where you can see it (beyond nameplate range): the mob is
        -- standing somewhere the database doesn't know - pointing at a far marker would lead you away
        local range = Q.Spots.PlateRange and Q.Spots.PlateRange() or 40
        if not bd or bd > range + 10 then GD.inView.far = true end
      end
      pick = pick or Q.Spots.Choose(entries, here, index or GD.focus)
      best = pick and pick.p
      c = GD.spotPick or {}
      GD.spotPick = c
      c.s, c.t, c.p = s, now, best
    end
  end
  best = best or D.Nearest(here or s.point, pts)
  local e = best and of[best]
  local tof = e and { id = e.id, li = e.li, key = best.key } or nil
  if (index or GD.focus) == GD.focus then
    GD.targetOf = tof
    -- (the arrow moved on to another objective: the guide's icon with it)
    if cur and cur.art and s.type == "complete" and GD.iconFor == s then
      local art = stepIcon(s)
      if art ~= cur.art then cur.art = art; T.Pic(cur.icon, art, 28, true) end
    end
  end
  return best or s.point, s, tof
end

-- Mobs for other quests in your log that live along the way to this step: kill them as you pass.
-- Returns "Name (Quest)" strings; also fills GD.wayKeys (npc keys) for the nameplate marks.
function GD:OnTheWay(s)
  local out, keys, named = {}, {}, {}
  -- (an escort: nothing else on the way - you stay with the one you're escorting)
  if GD.EscortOf(s) then return out end
  local here = D:PlayerPos()
  local tgt = GD:Target()
  if not here or not tgt or here.i ~= tgt.i then return out end
  -- (the way EverArrow walks you there; a straight line when it has none)
  local path = (Q.Arrow and Q.Arrow.Route and Q.Arrow.Route(here, tgt)) or { tgt }
  local legs, a = {}, here
  for _, p in ipairs(path) do legs[#legs + 1] = { a, p }; a = p end
  local function nearPath(p)
    if p.i ~= here.i then return false end
    for _, l in ipairs(legs) do
      local ax, ay, bx, by = l[1].x, l[1].y, l[2].x, l[2].y
      local dx, dy = bx - ax, by - ay
      local len2 = dx * dx + dy * dy
      local t = len2 > 0 and math.max(0, math.min(1, ((p.x - ax) * dx + (p.y - ay) * dy) / len2)) or 0
      local cx, cy = ax + dx * t, ay + dy * t
      if (p.x - cx) ^ 2 + (p.y - cy) ^ 2 < 120 * 120 then return true end
    end
    return false
  end
  local skip = {}
  for _, id in ipairs(s.quests or {}) do skip[id] = true end
  for id, e in pairs(QS.log) do
    if not e.complete and not skip[id] then
      local m = P.Meta(id)
      local open = m and m.lines and P.OpenLines(id, m) or {}
      for li, l in ipairs(m and m.lines or {}) do if open[li] then
        -- kill targets, and EVERY mob that can drop a quest item (not just the best one)
        local cands = {}
        if l.kind == "kill" then cands[1] = l.key
        elseif l.kind == "loot" then
          local it = tonumber(l.key:sub(2))
          for _, src in ipairs(P.ItemOnGround and P.ItemOnGround(it, D:ItemSources(it)) or D:ItemSources(it)) do
            if not src.vendor then cands[#cands + 1] = src.key end
          end
        end
        for _, srcKey in ipairs(cands) do
          if srcKey:sub(1, 1) == "c" and not keys[srcKey] then
            for _, p in ipairs(D:Points(srcKey)) do
              if not p.dungeon and nearPath(p) then
                keys[srcKey] = id
                if not named[id] then
                  named[id] = true
                  out[#out + 1] = c(white, (QS:Info(id) and QS:Info(id).title) or e.title or L("Quest %d", id))
                end
                break
              end
            end
          end
        end
      end end
    end
  end
  return out
end

-- ------------------------------------------------------------------ frame
-- ------------------------------------------------------------------ right-click menu
local menu, menuAnchor
local menuItems
-- (the items of a step's right-click menu: { text, tip, fn } - also for tests)
function GD.MenuItems(index) return menuItems(index) end
function menuItems(index)
  local s = (index == 0) and P.prevStep or (P.steps and P.steps[index])
  if not s then return {} end
  local items = {}
  local function add(text, tip, fn) items[#items + 1] = { L[text], tip and L[tip], fn } end
  -- the step you just finished: notes only
  if index == 0 then
    if Q.Author then Q.Author:MenuItems(s, 0, add) end
    return items
  end
  local ids = s.quests or {}
  add(L["Details"], L["Everything about this step"], function() if Q.Details then Q.Details:Show(index) end end)
  add(L["Point the arrow here"], L["Make this the step the arrow and map follow"], function() GD.focus = index; Q.Arrow.Picked(); GD:Refresh() end)
  if s.run and Q.RunGuide then
    Q.RunGuide.MenuItems(s, add)
  elseif #ids > 0 then
    -- (your latest pick wins: a focus from the tracker ends here)
    local function unfocus()
      if Q.char.focus then Q.char.focus = nil; Q:Print(L["focus off - back to the normal route"]) end
    end
    local S = Q.Party
    -- following a party leader: the leader's order goes first, so "Do this next" asks the leader
    -- (a step of several quests: one entry each)
    if S and S.Asks and S.Asks() then
      for _, id in ipairs(ids) do
        local i = QS:Info(id)
        local name = (i and i.title) or (QS.log[id] and QS.log[id].title) or ("#" .. id)
        add(#ids > 1 and L("Ask the leader to focus: %s", name) or L["Ask the leader to focus this"],
          L["Your party leader gets a card - Focus puts it first in their route and yours"], function()
          S.RequestFocus(id)
        end)
      end
    else
      add(L["Do this next"], L["Put this quest first in the route"], function()
        unfocus()
        -- (leading and helping a member with their focus: your own pick ends that)
        if S and S.helpFocus then S.EndHelp(true) end
        wipe(P.prefer); wipe(P.later)
        -- (with the earlier chain quests it still needs: "first" means it and what unlocks it)
        for _, id in ipairs(ids) do
          P.prefer[id] = true
          if not QS.log[id] and P.NeedChain then for q in pairs(P.NeedChain(id)) do P.prefer[q] = true end end
        end
        Q.Arrow.Picked(nil, ids)
        GD.focus = 1; P:Build()
      end)
    end
    add(L["Skip for now"], L["Move it to the back of the route for this session"], function()
      unfocus()
      for _, id in ipairs(ids) do P.later[id] = true; P.prefer[id] = nil end
      GD.focus = 1; P:Build()
    end)
    add(L["Remove from route"], L["Never route this quest again (/qc unskip brings it back)"], function()
      for _, id in ipairs(ids) do Q.char.skipped[id] = true end
      GD.focus = 1; P:SkipQuest(ids[1])
      Q:Print(L["removed from the route: "] .. (s.title or (s.titles and table.concat(s.titles, ", ")) or ""))
    end)
    -- a step of several quests (a dungeon run): take just one of them off the route (bug job T-0033, "Three Kings
    -- of Flame is a long chain and it wont let me skip in my dungeon route" - Skip and Remove take the whole run)
    -- (every quest of the step: a run's pick-ups and hand-ins inside too)
    local all = (P.StepQuests and P.StepQuests(s)) or ids
    if #all > 1 then
      for _, id in ipairs(all) do
        local i = QS:Info(id)
        local name = (i and i.title) or (QS.log[id] and QS.log[id].title) or ("#" .. id)
        add(L("Remove only %s", name), L["Never route this quest again (/qc unskip brings it back)"], function()
          Q.char.skipped[id] = true
          GD.focus = 1; P:SkipQuest(id)
          Q:Print(L["removed from the route: "] .. name)
        end)
      end
    end
  elseif s.type == "hearth" then
    add(L["Don't hearth this time"], L["Leave the hearthstone out of the route for 30 minutes"], function() GD.NoHearth() end)
    add(L["Never hearth in routes"], L["Turn the hearthstone off in the route (the page Your guide turns it back on)"], function() GD.NoHearth(true) end)
  elseif s.type == "fly" then
    add(L["Don't fly this time"], L["Run instead for the next 10 minutes"], function()
      Q.Flight.noFlyUntil = (GetTime and GetTime() or 0) + 600
      GD.focus = 1; P:Build()
    end)
    add(L["Never fly in routes"], L["Turn flight paths off in the route (the page Your guide turns them back on)"], function()
      Q.prefs.flights = false
      GD.focus = 1; P:Build()
    end)
  elseif s.type == "explore" then
    add(L["Skip for now"], L["Leave this area for later"], function()
      P.later["explore" .. s.area.key] = true; GD.focus = 1; P:Build()
    end)
    add(L["No exploring in routes"], L["Your route without the map exploration (/qc explore to turn back on)"], function()
      Q.char.noExplore = true; GD.focus = 1; P:Build()
    end)
  elseif s.type == "fp" then
    add(L["Skip for now"], L["Leave this flight path for later"], function()
      P.later["fp" .. s.node.id] = true; GD.focus = 1; P:Build()
    end)
    add(L["Remove from route"], L["Never send me to this flight master"], function()
      Q.char.noFP = Q.char.noFP or {}
      Q.char.noFP[s.node.id] = true
      GD.focus = 1; P:Build()
    end)
  elseif s.type == "task" and s.task and tostring(s.task.key):find("^helpfocus:") then
    -- (helping a party member with their focus: ends it, and tells them)
    add(L["Stop helping"], L["Back to your own route - your party member is told"], function()
      if Q.Party and Q.Party.EndHelp then Q.Party.EndHelp(true) end
      GD.focus = 1
    end)
  elseif s.type == "task" and s.task and s.task.grind and Q.Grind then
    add(L["Next stop"], L["On to the next mobs of the loop"], function() Q.Grind.Next() end)
    add(L["Other places"], L["The grind window: every good place for your level"], function() Q.Grind.Show() end)
  elseif s.type == "task" and s.task and s.task.secret and Q.Secrets then
    -- (a secret's step the game can't see done - an emote, a talk, a tame: you say so)
    add(L["Done - next step"], L["This step of the secret is done: go on with the next one"], function()
      Q.Secrets.MarkStep(s.task); GD.focus = 1
    end)
    add(L["Skip for now"], L["Leave this for later"], function()
      P.later["task" .. s.task.key] = true; GD.focus = 1; P:Build()
    end)
  elseif s.type == "task" and s.task then
    for i, x in ipairs(s.task.bring and s.task.items or {}) do
      if i <= 3 then add(L("Ways to get %s", D:Name("i" .. x.item)), L["Auction house, vendors, mobs, or made by you"], function() Q.ClassNeeds.Go(x.item, x.n) end) end
    end
    if s.task.lib == "no" then add(L["I have the key already"], L["On to the library"], function() Q.Library.SayHave() end) end
    add(L["Skip for now"], L["Leave this for later"], function()
      P.later["task" .. s.task.key] = true; GD.focus = 1; P:Build()
    end)
    add(L["Remove from route"], L["Don't suggest this again (/qc unskip brings it back)"], function()
      Q.char.noTask = Q.char.noTask or {}
      Q.char.noTask[s.task.key] = true
      GD.focus = 1; P:Build()
    end)
  elseif s.type == "buy" then
    add(L["Remove from route"], L["Not worth going for - don't suggest this item again"], function()
      Q.Gear:Deny(s.item, "trip"); GD.focus = 1; P:Build()
    end)
  end
  if Q.Author then Q.Author:MenuItems(s, index, add) end
  if Q.char.dmode then
    add(L["Leave dungeon mode"], L["Back to your normal route"], function() Q.Dungeons.LeaveMode() end)
  end
  if Q.char.emode and Q.Events then
    add(L["Leave event mode"], L["Back to your normal route"], function() Q.Events.Mode(nil); GD.focus = 1 end)
  end
  if Q.char.xmode and Q.Secrets then
    add(L["Leave secrets mode"], L["Back to your normal route"], function() Q.Secrets.Mode(nil); GD.focus = 1 end)
  end
  if Q.char.gmode and Q.Grind then
    add(L["Leave grind mode"], L["Back to your normal route"], function() Q.Grind.Stop(); GD.focus = 1 end)
  end
  if next(P.prefer) or next(P.later) then
    add(L["Back to the normal order"], L["Forget \"do this next\" / \"skip for now\""], function()
      wipe(P.prefer); wipe(P.later); GD.focus = 1; P:Build()
    end)
  end
  return items
end

function GD:Menu(index, anchor)
  if not menu then
    menu = CreateFrame("Frame", "QuesticusStepMenu", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    T.RFill(menu, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
    T.Border(menu, T.c.line, 6)
    menu.title = T.Text(menu, 11, T.c.gold)
    menu.title:SetPoint("TOPLEFT", 8, -7)
    menu.title:SetPoint("RIGHT", -8, 0)
    menu.title:SetWordWrap(false)
    menu.buttons = {}
    -- close when the mouse has been away for a moment
    local away = 0
    menu:SetScript("OnUpdate", function(self, el)
      if self:IsMouseOver() or (menuAnchor and menuAnchor:IsMouseOver()) then away = 0 return end
      away = away + el
      if away > 1.2 then self:Hide() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "QuesticusStepMenu") end
    Q.T.OneMenu(_G["QuesticusStepMenu"])
  end
  local items = menuItems(index)
  local s = (index == 0) and P.prevStep or P.steps[index]
  if not s then return items end
  menu.title:SetText(index == 0 and (L["Last step: "] .. GD.StepText(s, true)) or L("Step %d: %s", index, GD.StepText(s, true)))
  for i, it in ipairs(items) do
    local b = menu.buttons[i]
    if not b then
      b = T.Button(menu, "", 196, 20)
      menu.buttons[i] = b
    end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 6, -24 - (i - 1) * 22)
    b:SetText(it[1])
    b.tip = it[2]
    b:SetScript("OnClick", function() menu:Hide(); it[3]() end)
    b:Show()
  end
  for i = #items + 1, #menu.buttons do menu.buttons[i]:Hide() end
  -- (as wide as the longest entry - "Remove only <quest>" with a long quest name - up to 380 px)
  local w = 196
  for i = 1, #items do
    local lb = menu.buttons[i].label
    local tw = lb and lb.GetStringWidth and lb:GetStringWidth()
    if type(tw) == "number" and not Q.Secret(tw) and tw + 16 > w then w = math.min(380, math.floor(tw + 16)) end
  end
  for i = 1, #items do menu.buttons[i]:SetWidth(w) end
  menu:SetSize(w + 12, 30 + #items * 22)
  menu:ClearAllPoints()
  local x, y
  if GetCursorPosition then x, y = GetCursorPosition() end
  local sc = UIParent:GetEffectiveScale() or 1
  if x and y then menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc - 4, y / sc + 4)
  else menu:SetPoint("TOPLEFT", anchor or UIParent, "BOTTOMLEFT") end
  menuAnchor = anchor
  menu:Show()
  return items
end

local function newRow(parent)
  local r = CreateFrame("Button", nil, parent)
  r:SetHeight(20)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(14, 14)
  r.icon:SetPoint("LEFT", 6, 0)
  r.stripe = r:CreateTexture(nil, "ARTWORK")
  r.stripe:SetTexture("Interface\\Buttons\\WHITE8x8")
  r.stripe:SetPoint("TOPLEFT", 0, -2)
  r.stripe:SetPoint("BOTTOMLEFT", 0, 2)
  r.stripe:SetWidth(3)
  r.text = T.Text(r, 11, T.c.dim)
  r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
  r.text:SetPoint("RIGHT", -6, 0)
  r.text:SetWordWrap(false)
  T.Glow(r, 0.06)
  if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  r:SetScript("OnClick", function(self, btn)
    if btn == "RightButton" then GD:Menu(self.index, self); return end
    GD.focus = self.index
    Q.Arrow.Picked()
    GD:Refresh()
    if Q.Details then Q.Details:Show(self.index) end
  end)
  r:SetScript("OnEnter", function(self)
    local s = P.steps[self.index]
    if not s then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(GD.StepText(s), 1, 1, 1, true)
    for _, l in ipairs(objectiveLines(s)) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8, true) end
    if Q.Details then Q.Details:TooltipLines(GameTooltip, s) end
    for _, n in ipairs(Q.Author and Q.Author:NotesFor(s) or {}) do GameTooltip:AddLine(L["Note: "] .. n, 0.88, 0.69, 0.29, true) end
    GameTooltip:AddLine(L["Click: details, and point the arrow here - right-click: more (remove, do next ...)"], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return r
end

-- can the step be left out? (a boat and what a run needs first can't: everything after them hangs on it)
function GD.CanSkip(s)
  if not s or s.task and s.task.farm and #P.steps < 2 then return false end
  if s.stop and s.stop.kind == "ask" then return false end      -- (a question: its menu has the answers)
  if s.run or s.quests and s.quests[1] or s.item then return s.type ~= "prep" end
  return s.type == "hearth" or s.type == "fly" or s.type == "explore" or s.type == "fp" or s.type == "task" and s.task ~= nil
end
function GD.SkipTip(s)
  if s.run then return s.task.done and L["This is done: go on with the next step"] or L["Leave it out of this run"] end
  if s.task and s.task.grind then return L["On to the next mobs of the loop"] end
  if s.type == "hearth" then return L["Keep it for later: the quickest way there without your hearthstone, for 30 minutes. The page Your guide turns it off for good."] end
  if s.type == "fly" then return L["Run instead for the next 10 minutes"] end
  if s.task or s.type == "explore" or s.type == "fp" or s.type == "buy" then return L["Leave this for later"] end
  return L["Skip this quest - it won't be routed again (/qc unskip brings skipped quests back)."]
end
-- what the button says
function GD.SkipLabel(s)
  if not s then return "Skip" end
  if s.type == "hearth" then return "No hearthstone" end
  return s.run and s.task and s.task.done and "Done" or "Skip"
end
-- the hearthstone stays in the bag: the quickest way without it, right away (for half an hour, or `never`)
function GD.NoHearth(never)
  local F = Q.Flight
  if never then F.SetHearth(false) else F.HearthNotNow() end
  GD.skipAt = GetTime and GetTime() or 0
  GD.focus = 1
  P:Build()
  -- (what is next now, and the flight that would be quicker if it only were known)
  local s = P.steps[1]
  if not s or P.Idle() then return end
  Q:Print(never and L("Hearthstone off. Next: %s", GD.StepText(s)) or L("Without the hearthstone for 30 minutes. Next: %s", GD.StepText(s)))
  local to
  for _, x in ipairs(P.steps) do
    if x.type == "fly" or x.type == "boat" then break end
    if x.point and x.type ~= "fp" and x.type ~= "explore" then to = x.point; break end
  end
  local here = D:PlayerPos()
  local b = here and to and Q.prefs.flights ~= false and F.Better(here, to, P.Speed(Q.player.level))
  if b then
    local function short(n) return n.name:match("^(.-),") or n.name end
    Q:Print(L("Flying from %s to %s would be quicker, but that flight path hasn't been seen on this character. If you have it, open the flight map in %s once and the route uses it.",
      short(b.from), short(b.to), short(b.from)))
  end
end
-- Skip on the step you're on (the guide's button and the big window's)
function GD.SkipStep()
  local s = P.steps[GD.focus]
  if not GD.CanSkip(s) then return end
  -- (a second click of the same hurry: right after "No hearthstone" the button is the next step's Skip: a flight, a quest)
  local t = GetTime and GetTime() or 0
  if GD.skipAt and t - GD.skipAt < 1.5 then return end
  if s.type == "hearth" then GD.NoHearth() return end
  if s and s.run and Q.RunGuide then Q.RunGuide.Next(s); return end
  if s and s.task and s.task.grind and Q.Grind then Q.Grind.Next(); return end
  if s and s.task and s.task.farm then Q.Farm.Skip(s.task.key); GD.focus = 1; P:Build(); GD:Refresh(); return end
  -- (a run step leading to a hand-in / pick-up inside first: that's the quest the guide and arrow name)
  s = (P.FirstInside and P.FirstInside(s)) or s
  if Q.Habits then Q.Habits.Skipped(s) end
  if s and s.quests and s.quests[1] then
    for _, id in ipairs(s.quests) do Q.char.skipped[id] = true end
    GD.focus = 1
    P:SkipQuest(s.quests[1])
  elseif s then
    -- (the way there, or something that isn't a quest: as "Skip for now" in its menu)
    if s.type == "fly" then
      Q.Flight.noFlyUntil = t + 600
      Q:Print(L["No flights in the route for the next 10 minutes."])
    elseif s.type == "explore" then P.later["explore" .. s.area.key] = true
    elseif s.type == "fp" then P.later["fp" .. s.node.id] = true
    elseif s.item then P.later["buy" .. s.item] = true
    elseif s.task and tostring(s.task.key):find("^helpfocus:") then
      GD.focus = 1
      if Q.Party and Q.Party.EndHelp then Q.Party.EndHelp(true) end
      return
    elseif s.task then P.later["task" .. s.task.key] = true end
    GD.focus = 1
    P:Build()
  end
end

-- the map where a step is (nil: the one you're on)
function GD.ShowOnMap(index)
  -- (inside a dungeon: EverArrow's map of it)
  local st = P.steps and P.steps[index or GD.focus]
  if st and st.run and Q.RunGuide and Q.RunGuide.Map() then return end
  local p = GD:Target(index)
  if not p then return end
  local m = D:MapPos(p)
  if m and WorldMapFrame then
    if not WorldMapFrame:IsShown() then ToggleWorldMap() end
    WorldMapFrame:SetMapID(m)
  end
end
-- the x: tucks the guide away (user 2026-12-24: "we only tuck in now so the x will suffice"); closed only where it can't be
function GD.Close()
  if Q.Tuck and Q.Tuck.Tuck() then return end
  Q:HideGuide()
end

local function build()
  local g = Q.db.guide
  frame = T.Window("QuesticusGuide", g.w or WIDTH, g.h or 200, "Questicus", g)
  -- a spot you've put it in stays: Command Center's dock opens it there instead of out of its icon
  -- (ccOwnSpot), and the minimap button / commands bring it back there
  if g.at then frame.ccOwnSpot = true end
  frame.bar:HookScript("OnDragStop", function()
    frame.ccOwnSpot = true
    frame.__fromDock = nil
    Q.Ask.Moved()
  end)
  Q.T.Scale(frame, g.scale or 1)
  frame.title:SetText(Q.Color(T.HEX.accent, "Questicus"))
  -- the x tucks it away (Tuck.lua)
  frame.close:SetScript("OnClick", function() GameTooltip:Hide(); GD.Close(); Q.Ask.Closed() end)
  frame.close:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Tuck away"], 1, 1, 1)
    GameTooltip:AddLine(L["The guide makes way for something small. A click on that brings it back. How it looks: Options > General."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  frame.close:HookScript("OnLeave", function() GameTooltip:Hide() end)
  -- broom: clean up the quest log (quests not in the route, leftover quest items)
  frame.clean = CreateFrame("Button", nil, frame.bar)
  frame.clean:SetSize(20, 20)
  frame.clean:SetPoint("RIGHT", frame.close, "LEFT", -1, 0)
  frame.clean:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.clean.icon = frame.clean:CreateTexture(nil, "OVERLAY")
  frame.clean.icon:SetSize(15, 15)
  frame.clean.icon:SetPoint("CENTER")
  T.Pic(frame.clean.icon, Q.MEDIA .. "i_clean", 15)          -- own broom icon (the game has no broom icon file)
  frame.clean.icon:SetVertexColor(T.c.dim[1], T.c.dim[2], T.c.dim[3], 1)
  frame.clean:SetScript("OnClick", function() if Q.Cleanup then Q.Cleanup:Show() end end)
  frame.clean:SetScript("OnEnter", function(self)
    self.icon:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Clean up quest log"], 1, 1, 1)
    GameTooltip:AddLine(L["Abandon quests that aren't in your route and delete quest items nothing needs. Shows the list first."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  frame.clean:SetScript("OnLeave", function(self)
    self.icon:SetVertexColor(T.c.dim[1], T.c.dim[2], T.c.dim[3], 1)
    GameTooltip:Hide()
  end)
  -- dungeons: every dungeon's info and "get all quests" (dungeon mode)
  frame.dng = CreateFrame("Button", nil, frame.bar)
  frame.dng:SetSize(20, 20)
  frame.dng:SetPoint("RIGHT", frame.clean, "LEFT", -1, 0)
  frame.dng:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  -- (user 2026-12-13: a blue instance portal; while dungeon mode is on it turns, like an open portal)
  frame.dng.icon = frame.dng:CreateTexture(nil, "OVERLAY")
  frame.dng.icon:SetSize(16, 16)
  frame.dng.icon:SetPoint("CENTER")
  frame.dng.icon:SetTexture(Q.MEDIA .. "i_portal")
  frame.dng.icon:SetAlpha(0.6)
  -- (no snapping to the pixel grid: a 16 px texture turning would shimmer)
  if frame.dng.icon.SetSnapToPixelGrid then pcall(frame.dng.icon.SetSnapToPixelGrid, frame.dng.icon, false) end
  if frame.dng.icon.SetTexelSnappingBias then pcall(frame.dng.icon.SetTexelSnappingBias, frame.dng.icon, 0) end
  if frame.dng.icon.CreateAnimationGroup then
    local okA, ag = pcall(frame.dng.icon.CreateAnimationGroup, frame.dng.icon)
    local rot
    if okA and type(ag) == "table" and type(ag.CreateAnimation) == "function" then
      local okR, r = pcall(ag.CreateAnimation, ag, "Rotation")
      rot = okR and type(r) == "table" and r or nil
    end
    if rot then
      if ag.SetLooping then ag:SetLooping("REPEAT") end
      if rot.SetDegrees then rot:SetDegrees(-360) end
      if rot.SetDuration then rot:SetDuration(4) end
      if rot.SetOrigin then rot:SetOrigin("CENTER", 0, 0) end
      frame.dng.spin = ag
    end
  end
  -- turning while dungeon mode is on (open portal), still and a little dim while it's off; following a party
  -- leader's route ignores dungeon mode, so it stands still then too
  function GD.PortalSpin()
    local b = frame and frame.dng
    if not b then return end
    local on = Q.char.dmode ~= nil and not (P.Syncing and P.Syncing())
    if not b:IsMouseOver() then b.icon:SetAlpha(on and 1 or 0.6) end
    local spin = rawget(b, "spin")
    if type(spin) == "table" then
      local playing = spin.IsPlaying and spin:IsPlaying()
      if on and not playing then spin:Play() elseif not on and playing then spin:Stop() end
    end
  end
  frame.dng:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  frame.dng:SetScript("OnClick", function(self, button)
    if not Q.Dungeons then return end
    if button == "RightButton" then
      GameTooltip:Hide()
      Q.Dungeons.ToggleMode()
    else
      Q.Dungeons:Show()
    end
  end)
  frame.dng:SetScript("OnEnter", function(self)
    self.icon:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Dungeons"], 1, 1, 1)
    local dm = Q.char.dmode and D:Dungeon(Q.char.dmode)
    if dm then
      GameTooltip:AddLine(L["Dungeon mode"] .. ": " .. dm[1] .. (Q.char.dwing and (" - " .. Q.char.dwing) or ""), 0.35, 0.7, 1, true)
    end
    GameTooltip:AddLine(L["Levels, bosses, quests, XP and clear time of every dungeon - and \"Get all quests\" to route you through a dungeon's quests."], 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(L["Right-click: dungeon mode on or off (the dungeon you picked last)."], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  frame.dng:SetScript("OnLeave", function(self)
    GameTooltip:Hide()
    local on = Q.char.dmode ~= nil and not (P.Syncing and P.Syncing())
    self.icon:SetAlpha(on and 1 or 0.6)
  end)
  -- zones: which zones the route may use
  frame.zn = CreateFrame("Button", nil, frame.bar)
  frame.zn:SetSize(20, 20)
  frame.zn:SetPoint("RIGHT", frame.dng, "LEFT", -1, 0)
  frame.zn:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.zn.icon = frame.zn:CreateTexture(nil, "OVERLAY")
  frame.zn.icon:SetSize(15, 15)
  frame.zn.icon:SetPoint("CENTER")
  frame.zn.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
  frame.zn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(frame.zn.icon)
  frame.zn.icon:SetAlpha(0.75)
  frame.zn:SetScript("OnClick", function() if Q.Zones then Q.Zones:Show() end end)
  frame.zn:SetScript("OnEnter", function(self)
    self.icon:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Zones"], 1, 1, 1)
    GameTooltip:AddLine(L["Pick which zones your route may use."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  frame.zn:SetScript("OnLeave", function(self) self.icon:SetAlpha(0.75); GameTooltip:Hide() end)
  -- events: event mode (every quest of a holiday / world event)
  frame.ev = CreateFrame("Button", nil, frame.bar)
  frame.ev:SetSize(20, 20)
  frame.ev:SetPoint("RIGHT", frame.zn, "LEFT", -1, 0)
  frame.ev:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.ev.icon = frame.ev:CreateTexture(nil, "OVERLAY")
  frame.ev.icon:SetSize(15, 15)
  frame.ev.icon:SetPoint("CENTER")
  frame.ev.icon:SetTexture("Interface\\Icons\\INV_Misc_Ticket_Darkmoon_01")
  frame.ev.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(frame.ev.icon)
  frame.ev.icon:SetAlpha(0.75)
  if frame.ev.icon.SetDesaturated then frame.ev.icon:SetDesaturated(true) end
  GD.evButton = frame.ev
  -- (user 2026-12-13: the icon shows the event that's on - several on, it cycles through them; event mode: that
  -- event's; none on: the Darkmoon ticket, grey. The running list is worked out once a minute)
  local EV_DEFAULT = "Interface\\Icons\\INV_Misc_Ticket_Darkmoon_01"
  local evRunning, evRunningAt, evIdx, evAcc = {}, -1e9, 0, 0
  function GD.EventsRunning(force)
    local now = GetTime and GetTime() or 0
    if force or now - evRunningAt > 60 then
      evRunningAt = now
      wipe(evRunning)
      local EVm = Q.Events
      if EVm and EVm.LIST and EVm.Active then
        for _, e in ipairs(EVm.LIST) do
          local ok, on = pcall(EVm.Active, e.key)
          if ok and on and e.icon then evRunning[#evRunning + 1] = e end
        end
      end
    end
    return evRunning
  end
  function GD.EventIcon()
    local b = frame and frame.ev
    if not b then return end
    local mode = Q.char.emode and Q.Events and Q.Events.BY and Q.Events.BY[Q.char.emode]
    local list = GD.EventsRunning()
    local tex, lit
    if mode then
      tex, lit = mode.icon or EV_DEFAULT, true
    elseif #list > 0 then
      if evIdx < 1 or evIdx > #list then evIdx = 1 end
      tex, lit = list[evIdx].icon, true
    else
      tex, lit = EV_DEFAULT, false
    end
    b.icon:SetTexture(tex)
    if b.icon.SetDesaturated then b.icon:SetDesaturated(not lit) end
    if not b:IsMouseOver() then b.icon:SetAlpha(mode and 1 or (lit and 0.9 or 0.75)) end
  end
  -- (several running and no event mode: the next one every 3 s)
  frame.ev:SetScript("OnUpdate", function(self, el)
    evAcc = evAcc + (el or 0)
    if evAcc < 3 then return end
    evAcc = 0
    local list = GD.EventsRunning()
    if not Q.char.emode and #list > 1 then evIdx = evIdx % #list + 1 end
    GD.EventIcon()   -- (also an event ending / starting while the guide sits open)
  end)
  frame.ev:SetScript("OnClick", function(self) if Q.Events then GameTooltip:Hide(); Q.Events:Menu(self) end end)
  frame.ev:SetScript("OnEnter", function(self)
    self.icon:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Events"], 1, 1, 1)
    GameTooltip:AddLine(Q.char.emode and L("Event mode: %s", Q.Events.Name(Q.char.emode))
      or L["Holiday and world event quests stay out of your route - pick an event to route all of its quests."], 0.8, 0.8, 0.8, true)
    local running = GD.EventsRunning and GD.EventsRunning() or {}
    if #running > 0 then
      local names = {}
      for _, e in ipairs(running) do names[#names + 1] = Q.Events.Name(e.key) end
      local lang = Q.Lang and Q.Lang() or "enUS"
      local sep = (lang == "zhCN" or lang == "zhTW") and "、" or ", "
      GameTooltip:AddLine(L("On now: %s", table.concat(names, sep)), 0.45, 0.85, 0.45, true)
    end
    GameTooltip:Show()
  end)
  frame.ev:SetScript("OnLeave", function(self) GameTooltip:Hide(); self.icon:SetAlpha(1); GD.EventIcon() end)
  -- secrets: the Secrets window - route one secret or all of them (secrets mode)
  frame.sx = CreateFrame("Button", nil, frame.bar)
  frame.sx:SetSize(20, 20)
  frame.sx:SetPoint("RIGHT", frame.ev, "LEFT", -1, 0)
  frame.sx:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.sx.icon = frame.sx:CreateTexture(nil, "OVERLAY")
  frame.sx.icon:SetSize(16, 16)
  frame.sx.icon:SetPoint("CENTER")
  -- (user 2026-12-13: a "shh" - a head with a finger to its lips; a white glyph, tinted: dim off, gold on)
  frame.sx.icon:SetTexture(Q.MEDIA .. "i_secret")
  frame.sx.icon:SetVertexColor(T.c.dim[1], T.c.dim[2], T.c.dim[3], 1)
  GD.sxButton = frame.sx
  frame.sx:SetScript("OnClick", function() GameTooltip:Hide(); if Q.Secrets and Q.Secrets.Toggle then Q.Secrets.Toggle() end end)
  frame.sx:SetScript("OnEnter", function(self)
    self.icon:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Secrets"], 1, 1, 1)
    GameTooltip:AddLine(Q.char.xmode and L("Secrets mode: %s", Q.Secrets.ModeName(Q.char.xmode))
      or L["Hidden quest chains, free bags, secret pets and toys - pick one (or all) and the route does only that."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  function GD.SecretsTint()
    local b = frame and frame.sx
    if not b or b:IsMouseOver() then return end
    local c = Q.char.xmode ~= nil and T.c.gold or T.c.dim
    b.icon:SetVertexColor(c[1], c[2], c[3], 1)
  end
  frame.sx:SetScript("OnLeave", function() GameTooltip:Hide(); GD.SecretsTint() end)
  frame.lvl = T.Text(frame.bar, 11, T.c.dim)
  -- grind mode: the best places to kill mobs of your level (crossed swords; gold while it's on)
  frame.gr = CreateFrame("Button", nil, frame.bar)
  frame.gr:SetSize(20, 20)
  frame.gr:SetPoint("RIGHT", frame.sx, "LEFT", -1, 0)
  frame.gr:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.gr.icon = frame.gr:CreateTexture(nil, "OVERLAY")
  frame.gr.icon:SetSize(16, 16)
  frame.gr.icon:SetPoint("CENTER")
  frame.gr.icon:SetTexture(Q.MEDIA .. "i_grind")
  frame.gr.icon:SetVertexColor(T.c.dim[1], T.c.dim[2], T.c.dim[3], 1)
  frame.gr:SetScript("OnClick", function() GameTooltip:Hide(); if Q.Grind then Q.Grind.Toggle() end end)
  frame.gr:SetScript("OnEnter", function(self)
    self.icon:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Grind mode"], 1, 1, 1)
    local g = Q.Grind and Q.Grind.On()
    GameTooltip:AddLine(g and L("Grinding: %s", Q.Grind.MobNames(g)) or L["No quests, just mobs: the best places for your level, few casters, and the arrow leads you round them."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  function GD.GrindTint()
    local b = frame and frame.gr
    if not b or b:IsMouseOver() then return end
    local c = Q.char.gmode ~= nil and T.c.gold or T.c.dim
    b.icon:SetVertexColor(c[1], c[2], c[3], 1)
  end
  frame.gr:SetScript("OnLeave", function() GameTooltip:Hide(); GD.GrindTint() end)
  -- the gear guide (a breastplate): what to wear at your level, or at 60, and where it comes from
  frame.gg = CreateFrame("Button", nil, frame.bar)
  frame.gg:SetSize(20, 20)
  frame.gg:SetPoint("RIGHT", frame.gr, "LEFT", -1, 0)
  frame.gg:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.gg.icon = frame.gg:CreateTexture(nil, "OVERLAY")
  frame.gg.icon:SetSize(16, 16)
  frame.gg.icon:SetPoint("CENTER")
  frame.gg.icon:SetTexture(Q.MEDIA .. "i_gear")
  frame.gg.icon:SetVertexColor(T.c.dim[1], T.c.dim[2], T.c.dim[3], 1)
  frame.gg:SetScript("OnClick", function() GameTooltip:Hide(); if Q.GearGuide then Q.GearGuide.Toggle() end end)
  frame.gg:SetScript("OnEnter", function(self)
    self.icon:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Gear guide"], 1, 1, 1)
    GameTooltip:AddLine(Q.GearLevel.On() and L["Your next best pieces, slot by slot"] or L["What to wear at level 60 for your spec, how much better it is than yours, and a click to get it."], 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  frame.gg:SetScript("OnLeave", function(self) GameTooltip:Hide(); self.icon:SetVertexColor(T.c.dim[1], T.c.dim[2], T.c.dim[3], 1) end)
  function GD.GearButton()
    -- the icons you want up here, next to each other (Options > General; user 2026-12-22: "in settings have toggles to
    -- show icons at the top or not, since they will now be available via the menu")
    local g0, prev, sig = Q.db.guide, frame.close, {}
    local off = type(g0.iconOff) == "table" and g0.iconOff or {}
    for i, e in ipairs(GD.ICONS) do sig[i] = (GD.IconsOn() and not off[e[1]]) and "1" or "0" end
    -- (they don't all fit next to the name: a line of their own under it)
    local n = 0
    for _, s in ipairs(sig) do if s == "1" then n = n + 1 end end
    if frame.menu == nil or type(frame.menu) == "function" then frame.menu = false end   -- (not made yet)
    local tw = frame.title:GetStringWidth()
    tw = type(tw) == "number" and not Q.Secret(tw) and tw or 90
    local row = n > 0 and 10 + tw + 6 + (frame.menu and frame.menu:GetWidth() or 20) + 6 + (frame.menu and frame.mode:GetWidth() + 6 or 56) + 21 + n * 21 + 46 > (frame.sizing == true and frame:GetWidth() or g0.w or WIDTH)
    local under = 30 + (Q.Hub and Q.Hub.BarH() or 0)
    GD.iconRow = row or nil
    local key = table.concat(sig) .. (row and ":" .. under or "")
    if key == GD.iconKey then return end
    GD.iconKey = key
    for i, e in ipairs(GD.ICONS) do
      local b = frame[e[1]]
      b:SetShown(sig[i] == "1")
      if sig[i] == "1" and row then
        -- (left to right in the order of the menu)
        n = n - 1
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", frame, "TOPLEFT", 10 + n * 27, -under)
      elseif sig[i] == "1" then b:ClearAllPoints(); b:SetPoint("RIGHT", prev, "LEFT", -1, 0); prev = b end
    end
    frame.lvl:SetPoint("RIGHT", prev, "LEFT", -6, 0)
  end
  GD.GearButton()
  -- between the title and the buttons: when the window is narrow it shortens (never runs over the title)
  -- Menu: every mode, the windows and the settings (Today.lua) - user 2026-12-22: "add menu button at the top next to the
  -- questicus name, that provides all the modes and different tasks ... and also the settings"
  -- (between them the mode you play - Modes.lua)
  frame.mode = T.Button(frame.bar, "", 50, 18)
  frame.mode:SetPoint("LEFT", frame.bar, "LEFT", 115, 0)
  frame.mode:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.mode:SetScript("OnClick", function(self) GameTooltip:Hide(); Q.Modes.Menu(self) end)
  function GD.ModeButton()
    local b = frame.mode
    local name, now = Q.Modes.Label()
    b.tip = (now and now.text .. "\n" .. L("%s waits underneath. One button brings it back.", Q.Modes.Name()) or L("Mode: %s.", name) .. " " .. Q.Modes.Text())
      .. "\n" .. L["Click: swap modes"]
    -- (no room for the name: its first letters)
    local tw = frame.title:GetStringWidth()
    tw = type(tw) == "number" and not Q.Secret(tw) and tw > 0 and tw or 75
    local w = frame.sizing == true and frame:GetWidth() or GD.Width()
    local mw = frame.menu and frame.menu:GetWidth() or 20
    -- (Refresh comes by all the time: nothing up here is touched while it stays the same, and the two buttons stand on the bar itself, never on
    -- the name's text - "buttons in route planner title bar keep vanishing when interacting with other parts of the addon", 2026-12-26)
    local sig = table.concat({ L[name], math.floor(tw + 0.5), math.floor(w + 0.5), math.floor(mw + 0.5), tostring(T.FONT) }, "|")
    if b.sig ~= sig then
      b.sig = sig
      b:SetText(name)
      GD.Snug(b, 40)
      if 10 + tw + 6 + b:GetWidth() + 6 + mw + 6 + 46 + 24 > w then b:SetText(Q.Modes.Short(name)); GD.Snug(b, 26) end
      GD.barX = 34 + math.floor(tw + 0.5) + 6
      GD.PlaceBar()
    end
    b.now = now ~= nil
    b:Light()
  end
  -- the menu in the corner, the name, the mode: each at its own place on the bar
  function GD.PlaceBar()
    local x = GD.barX or 115
    frame.title:ClearAllPoints(); frame.title:SetPoint("LEFT", frame.bar, "LEFT", 34, 0)
    frame.mode:ClearAllPoints(); frame.mode:SetPoint("LEFT", frame.bar, "LEFT", x, 0)
    if frame.menu then frame.menu:ClearAllPoints(); frame.menu:SetPoint("LEFT", frame.bar, "LEFT", 8, 0) end
  end
  -- (gold edge: something just for now lies on it)
  function frame.mode:Light() T.SetBorderColor(self, unpack(self.now and T.c.gold or T.c.accent)); self.label:SetTextColor(unpack(T.c.text)) end
  frame.mode.now = false
  frame.mode:HookScript("OnLeave", function(s) s:Light() end)
  -- (three lines in the left corner, before the name - user 2026-12-28: "a small button in the left corner before Questicus thats is just three
  -- lines, the traditional menu stack icon")
  frame.menu = T.Button(frame.bar, "", 20, 18)
  frame.menu:SetPoint("LEFT", frame.bar, "LEFT", 8, 0)
  frame.menu.lines = {}
  for i = 1, 3 do
    local l = frame.menu:CreateTexture(nil, "OVERLAY")
    l:SetSize(10, 1.5); l:SetPoint("CENTER", 0, (2 - i) * 4)
    l:SetColorTexture(1, 1, 1, 1)
    frame.menu.lines[i] = l
  end
  function frame.menu:Light(c) for _, l in ipairs(self.lines) do l:SetVertexColor(c[1], c[2], c[3], 1) end end
  frame.menu:Light(T.c.gold)
  frame.menu:HookScript("OnEnter", function(s) s:Light(T.c.text) end)
  frame.menu:HookScript("OnLeave", function(s) s:Light(T.c.gold) end)
  frame.menu:SetFrameLevel(frame.bar:GetFrameLevel() + 2)
  frame.menu.tip = "Everything Questicus can do, and the settings."
  frame.menu:SetScript("OnClick", function(self) GameTooltip:Hide(); if Q.Today then Q.Today.Dropdown(self) end end)
  frame.lvl:SetPoint("LEFT", frame.mode, "RIGHT", 6, 0)
  -- the strip of a farm (Farm.lua): the item it's for, how much is missing, how long it takes
  local st = CreateFrame("Button", nil, frame)
  frame.strip = st
  st:SetPoint("TOPLEFT", 8, -34); st:SetPoint("TOPRIGHT", -8, -34)
  st:SetHeight(40)
  T.RFill(st, { T.c.bg2[1], T.c.bg2[2], T.c.bg2[3], 0.95 }, 6)
  st.icon = st:CreateTexture(nil, "ARTWORK"); st.icon:SetSize(28, 28); st.icon:SetPoint("LEFT", 6, 1)
  st.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  T.RoundIcon(st.icon)
  st.stop = T.Button(st, "Stop", 46, 18); st.stop:SetPoint("RIGHT", -6, 2)
  st.stop:SetScript("OnClick", function() Q.Farm.Stop() end)
  st.name = T.Text(st, 12, T.c.text); st.name:SetPoint("TOPLEFT", 42, -4); st.name:SetPoint("TOPRIGHT", -58, -4); st.name:SetWordWrap(false)
  st.sub = T.Text(st, 10, T.c.gold); st.sub:SetPoint("TOPLEFT", 42, -20); st.sub:SetPoint("TOPRIGHT", -58, -20); st.sub:SetWordWrap(false)
  st.bar = T.Bar(st, 200, 3); st.bar:SetPoint("BOTTOMLEFT", 4, 1); st.bar:SetPoint("BOTTOMRIGHT", -4, 1)
  st:SetScript("OnClick", function() GameTooltip:Hide(); local f = Q.char.farm; Q.Farm.Show(f and f.kind or "reals", f and f.fac) end)
  st:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if self.item then Q.GearWhy.Quiet(function() GameTooltip:SetHyperlink("item:" .. self.item) end); GameTooltip:AddLine(" ") else GameTooltip:AddLine(self.name:GetText() or "", 1, 1, 1) end
    GameTooltip:AddLine(self.sub:GetText() or "", 1, 0.82, 0, true)
    GameTooltip:AddLine(L["Click: the farming window"], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  st:SetScript("OnLeave", function() GameTooltip:Hide() end)
  st:Hide()
  frame.lvl:SetJustifyH("RIGHT")
  frame.lvl:SetWordWrap(false)
  frame.xp = T.Bar(frame, (g.w or WIDTH) - 8, 3)
  frame.xp:SetPoint("TOPLEFT", 4, -26)
  frame.xp:SetPoint("TOPRIGHT", -4, -26)

  cur = CreateFrame("Frame", nil, frame)
  GD.cur = cur
  cur:SetPoint("TOPLEFT", 8, -34)
  cur:SetPoint("RIGHT", -8, 0)
  -- dungeon mode: which dungeon, and the way out of it
  -- (a part of the step box, over it: where the step is drawn the bar is too - user 2026-12-24, its room was left empty)
  -- (also what else runs just for now, and the way back after a swap - Modes.lua)
  local mb = CreateFrame("Frame", nil, cur)
  mb:SetHeight(24)
  mb.bg = T.RFill(mb, { 0.55, 0.3, 0.85, 0.2 })
  T.Border(mb, { 0.75, 0.45, 1, 0.9 })
  mb.icon = mb:CreateTexture(nil, "ARTWORK"); mb.icon:SetSize(14, 14); mb.icon:SetPoint("LEFT", 7, 0); T.Pic(mb.icon, Q.MEDIA .. "i_dungeon", 14)
  mb.leave = T.Button(mb, "Leave dungeon mode", 120, 18)
  mb.leave:SetPoint("RIGHT", -3, 0)
  mb.yes = T.Button(mb, "Yes", 40, 18)
  mb.yes:SetPoint("RIGHT", mb.leave, "LEFT", -4, 0)
  mb.yes:SetScript("OnClick", function() GameTooltip:Hide(); Q.Modes.StillYes() end)
  mb.yes:Hide()
  mb.look = false
  mb:EnableMouse(true)
  mb:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    local b = s.look
    if not b then return end
    if b.kind == "dungeon" then GameTooltip:AddLine(L["Dungeon mode"] .. ": " .. b.text, 0.75, 0.55, 1) else GameTooltip:AddLine(b.text, 1, 0.82, 0, true) end
    if b.kind ~= "undo" then GameTooltip:AddLine(L("%s waits underneath. One button brings it back.", Q.Modes.Name()), 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
  end)
  mb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  mb.leave:SetScript("OnClick", function() GameTooltip:Hide(); if mb.look then mb.look.fn() end end)
  mb.name = T.Text(mb, 12, T.c.text); mb.name:SetPoint("LEFT", mb.icon, "RIGHT", 6, 0); mb.name:SetPoint("RIGHT", mb.leave, "LEFT", -8, 0)
  mb.name:SetJustifyH("LEFT"); mb.name:SetWordWrap(false)
  mb:Hide()
  frame.modebar = mb
  cur.bg = T.RFill(cur, { T.c.bg2[1], T.c.bg2[2], T.c.bg2[3], 0.95 }, 8)
  T.Border(cur, { T.c.accent[1], T.c.accent[2], T.c.accent[3], 0.45 }, 8)
  cur:EnableMouse(true)
  cur:SetScript("OnMouseUp", function(self, btn)
    if btn == "RightButton" then GD:Menu(GD.focus, self); return end
    if btn == "LeftButton" and Q.Details then Q.Details:Toggle(GD.focus) end
  end)
  cur:SetScript("OnEnter", function(self)
    local s = P.steps and P.steps[GD.focus]
    if not s or not Q.Details then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(GD.StepText(s), 1, 1, 1, true)
    Q.Details:TooltipLines(GameTooltip, s)
    -- (a dungeon: what is left of each quest)
    if s.type == "complete" and GD.DungeonOf(s) then
      for i, l in ipairs(GD.DungeonLines(s)) do
        if i > 30 then GameTooltip:AddLine("...", 0.6, 0.6, 0.6) break end
        GameTooltip:AddLine(l, 1, 1, 1, true)
      end
    end
    GameTooltip:AddLine(L["Click for all details"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  cur:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cur.icon = cur:CreateTexture(nil, "ARTWORK")
  cur.icon:SetSize(28, 28)
  cur.icon:SetPoint("TOPLEFT", 8, -8)
  -- a dungeon run looks like every other step (user 2026-12-26: "this looks sloppy lets design a couple ways to do this to fit in the new
  -- looks of things" - "A"): only its picture and its name are violet. The picture on a tile of its own, as big as the others' icons
  cur.tile = CreateFrame("Frame", nil, cur)
  cur.tile:SetSize(28, 28)
  cur.tile:SetPoint("TOPLEFT", 8, -8)
  T.RFill(cur.tile, { 0.17, 0.137, 0.22, 1 }, 5)
  cur.tile.icon = cur.tile:CreateTexture(nil, "ARTWORK")
  cur.tile.icon:SetSize(20, 20); cur.tile.icon:SetPoint("CENTER")
  T.Pic(cur.tile.icon, Q.MEDIA .. "i_dungeon", 20)
  cur.tile.icon:SetVertexColor(0.8, 0.65, 1, 1)
  cur.tile:Hide()
  cur.num = T.Text(cur, 9, T.c.dim)
  cur.num:SetPoint("TOP", cur.icon, "BOTTOM", 0, -2)
  cur.text = T.Text(cur, 13, T.c.text)
  cur.text:SetPoint("TOPLEFT", cur.icon, "TOPRIGHT", 8, 0)
  cur.text:SetPoint("RIGHT", -8, 0)
  cur.obj = T.Text(cur, 11, T.c.text)
  cur.obj:SetPoint("TOPLEFT", cur.text, "BOTTOMLEFT", 0, -4)
  cur.obj:SetPoint("RIGHT", -8, 0)
  cur.obj:SetSpacing(2)
  cur.info = T.Text(cur, 11, T.c.accent)
  cur.info:SetPoint("TOPLEFT", cur.obj, "BOTTOMLEFT", 0, -4)
  -- (a dungeon: how many bosses and quests, under where it is)
  cur.sum = T.Text(cur, 11, T.c.dim)
  cur.sum:SetWordWrap(false)
  cur.sum:Hide()
  cur.up = T.Text(cur, 11, T.c.good)
  cur.up:SetPoint("TOPLEFT", cur.info, "BOTTOMLEFT", 0, -3)
  cur.up:SetPoint("RIGHT", -8, 0)
  -- (a click on the upgrade: where its percentage comes from)
  cur.upBtn = CreateFrame("Button", nil, cur)
  cur.upBtn:SetPoint("TOPLEFT", cur.up, "TOPLEFT", -2, 2)
  cur.upBtn:SetPoint("BOTTOMRIGHT", cur.up, "BOTTOMRIGHT", 2, -2)
  cur.upBtn:SetFrameLevel((cur:GetFrameLevel() or 1) + 3)
  cur.upBtn:SetScript("OnClick", function() if cur.upItem and Q.GearWhy then Q.GearWhy:Show(cur.upItem) end end)
  cur.upBtn:SetScript("OnEnter", function(b)
    if not cur.upItem then return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L["Click: why it's better, stat by stat"], 1, 1, 1)
    GameTooltip:Show()
  end)
  cur.upBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cur.upBtn:Hide()
  cur.skip = T.Button(cur, L["Skip"], 46, 18)
  cur.skip.tip = L["Skip this quest - it won't be routed again (/qc unskip brings skipped quests back)."]
  cur.skip:SetScript("OnClick", function() GD.SkipStep() end)
  cur.map = T.Button(cur, L["Map"], 46, 18)
  -- a dungeon run: the game's group finder (LFG.lua lays a secure button over this one)
  cur.lfg = T.Button(cur, L["Group finder"], 84, 18)
  cur.lfg.tip = L["Open the game's group finder to look for or list a group for this dungeon"]
  if Q.LFG and Q.LFG.Overlay then Q.LFG.Overlay(cur.lfg) end
  cur.lfg:Hide()
  -- a hearth step: use the hearthstone (a secure button: only a real click may use an item)
  cur.hs = T.Button(cur, L["Hearthstone"], 90, 18)
  cur.hs.tip = L["Use your Hearthstone"]
  if Q.SecureOverlay then
    Q.SecureOverlay(cur.hs, "QuesticusHearthButton", function() return "/use item:" .. (Q.Flight.HS_ITEM or 6948) end,
      L["Can't use it from here in combat - use your Hearthstone from your bags."])
  end
  cur.hs:Hide()
  -- long step text folds down to a few lines: the little arrow at the bottom centre opens / closes it
  cur.more = CreateFrame("Button", nil, cur)
  cur.more:SetSize(22, 14)
  cur.more:SetPoint("BOTTOM", 0, 6)
  cur.more.t = cur.more:CreateTexture(nil, "ARTWORK")
  cur.more.t:SetPoint("CENTER")
  cur.more.t:SetSize(20, 20)
  cur.more:SetScript("OnClick", function(self)
    GD.unfold = (GD.unfold ~= GD.foldKey) and GD.foldKey or nil
    GD:Refresh()
  end)
  cur.more:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(GD.unfold == GD.foldKey and L["Show less"] or L["Show all"], 1, 1, 1)
    GameTooltip:Show()
  end)
  cur.more:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cur.more:Hide()
  -- the quests of a dungeon run: open or closed, a word at the end of the line that counts them
  cur.fold = CreateFrame("Button", nil, cur)
  cur.fold:SetHeight(18)
  cur.fold.label = T.Text(cur.fold, 11, T.c.gold)
  cur.fold.label:SetPoint("RIGHT", 0, 0)
  cur.fold:SetScript("OnEnter", function(s)
    s.label:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:SetText(L["Show or hide the dungeon's quests and what's left of each"], 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  cur.fold:SetScript("OnLeave", function(s) s.label:SetTextColor(T.c.gold[1], T.c.gold[2], T.c.gold[3]); GameTooltip:Hide() end)
  cur.fold:SetScript("OnClick", function()
    GameTooltip:Hide()
    Q.db.guide.dunOpen = not Q.db.guide.dunOpen or nil
    GD:Refresh()
  end)
  cur.fold:Hide()
  -- (each quest a line: its name, and how far it is at the right)
  cur.rows = {}
  cur.rest = T.Text(cur, 11, T.c.dim)
  cur.rest:SetWordWrap(false)
  cur.rest:Hide()
  -- (the map at the objective; EverArrow has already put its pin there)
  cur.map.tip = L["Open the map where this objective is"]
  cur.map:SetScript("OnClick", function() GD.ShowOnMap() end)

  -- the route list scrolls (mouse wheel) inside whatever room the window has
  local sc = CreateFrame("ScrollFrame", nil, frame)
  -- the step you just finished (right-click: notes)
  frame.prev = CreateFrame("Button", nil, frame)
  frame.prev:SetHeight(14)
  frame.prev:SetPoint("TOPLEFT", cur, "BOTTOMLEFT", 6, -3)
  frame.prev:SetPoint("RIGHT", cur, "RIGHT", -6, 0)
  if frame.prev.RegisterForClicks then frame.prev:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  frame.prev.text = T.Text(frame.prev, 10, T.c.dim)
  frame.prev.text:SetPoint("LEFT", 0, 0)
  frame.prev.text:SetPoint("RIGHT", 0, 0)
  frame.prev.text:SetJustifyH("LEFT")
  frame.prev.text:SetWordWrap(false)
  frame.prev:SetScript("OnClick", function(self) if P.prevStep then GD:Menu(0, self) end end)
  frame.prev:SetScript("OnEnter", function(self)
    if not P.prevStep then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Last step: "] .. GD.StepText(P.prevStep), 1, 1, 1, true)
    for _, n in ipairs(Q.Author and Q.Author:NotesFor(P.prevStep) or {}) do GameTooltip:AddLine(L["Note: "] .. n, 0.88, 0.69, 0.29, true) end
    if Q.Author and Q.Author:IsAuthor() then GameTooltip:AddLine(L["Click: add a note to it"], 0.6, 0.6, 0.6) end
    GameTooltip:Show()
  end)
  frame.prev:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the list stays under the step box and inside its own area (never drawn over the step)
  if sc.SetClipsChildren then sc:SetClipsChildren(true) end
  cur:SetFrameLevel((sc:GetFrameLevel() or 1) + 6)
  sc:SetPoint("TOPLEFT", cur, "BOTTOMLEFT", 0, -20)
  sc:SetPoint("RIGHT", -8, 0)
  sc:SetHeight(20)                      -- (GD:Layout gives it the room left under the step box)
  sc:EnableMouseWheel(true)
  frame.scroll = sc
  frame.next = CreateFrame("Frame", nil, sc)
  frame.next:SetSize((g.w or WIDTH) - 16, 1)
  sc:SetScrollChild(frame.next)
  function sc:Room() return math.max(0, (frame.next:GetHeight() or 0) - (self:GetHeight() or 0)) end
  -- only the rows inside the list's area show (a row scrolled out of it can't peek out over the
  -- step box, whatever the client does with clipping)
  function sc:Window()
    local v, h = self:GetVerticalScroll() or 0, self:GetHeight() or 0
    for i, r in ipairs(rows) do
      local top = (i - 1) * 20
      r:SetShown(r.wanted and top >= v - 1 and top + 20 <= v + h + 1 or false)
    end
  end
  function sc:ScrollTo(v)
    self:SetVerticalScroll(math.max(0, math.min(self:Room(), v)))
    self.bar:Update()
    self:Window()
  end
  local function byHand(v)
    sc.byHand = true                    -- (scrolled by you: left there until the route moves on)
    sc:ScrollTo(v)
  end
  local function wheel(delta) byHand((sc:GetVerticalScroll() or 0) - delta * 40) end
  sc:SetScript("OnMouseWheel", function(_, delta) wheel(delta) end)
  -- (in the margin beside the list, under the resize grip; one line high: too short for a bar, the mouse wheel does it)
  sc.bar = T.ScrollBar(frame, { area = sc, x = 2, level = 8, least = 40, step = 20, set = byHand, wheel = wheel,
    get = function() return sc:GetVerticalScroll() or 0, sc:Room(), sc:GetHeight() or 0 end })
  sc:HookScript("OnSizeChanged", function(self, w)
    if w and w > 0 then frame.next:SetWidth(w) end
    GD:ScrollNext()
  end)

  -- resize from the bottom-right corner; right-click the grip to go back to the automatic size
  frame:SetResizable(true)
  GD.Bounds(140)
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:RegisterForClicks("RightButtonUp")
  grip:SetScript("OnMouseDown", function(_, btn)
    if btn == "LeftButton" and not g.locked then frame.sizing = true; frame:StartSizing("BOTTOMRIGHT") end
  end)
  grip:SetScript("OnMouseUp", function(_, btn)
    if btn ~= "LeftButton" or frame.sizing ~= true then return end
    frame.sizing = nil
    frame:StopMovingOrSizing()
    -- (inside a dungeon it is the boss window's size you change, not the route's)
    if Q.RunWindow and Q.RunWindow.shown then
      Q.RunWindow.Resized(frame:GetWidth(), frame:GetHeight())
      local at = T.PlaceOf(frame)
      if at then g.at = at else T.PlaceAt(frame, g.at) end
      frame.ccOwnSpot = true
      Q.RunWindow.Draw()
      Q.Slide.Follow(true)
      return
    end
    -- (at the level 60 menu only the width is yours to set: its height would become the route list's)
    g.w = math.floor(frame:GetWidth() + 0.5)
    if not GD.menuH then g.h = math.floor(frame:GetHeight() + 0.5) end
    local at = T.PlaceOf(frame)
    if at then g.at = at else T.PlaceAt(frame, g.at) end
    frame.ccOwnSpot = true
    frame.scroll.byHand = nil           -- (resized: the list starts at the next step again)
    GD:Refresh()
    Q.Slide.Follow(true)
  end)
  grip:SetScript("OnClick", function() if Q.RunWindow and Q.RunWindow.shown then Q.RunWindow.ResetSize() else GD:ResetSize() end end)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Drag to resize"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: back to the automatic size"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.grip = grip
  frame:HookScript("OnSizeChanged", function(self, w)
    if self.sizing == true and Q.RunWindow and Q.RunWindow.shown then Q.Throttle("runsizing", 0.03, function() if self.sizing == true then Q.RunWindow.Draw() end end)
    elseif self.sizing == true then GD:Layout() end
    -- (its icon bar is as long as it is)
    if Q.Hub and (Q.Hub.Bar() == "beside" or Q.Hub.Bar() == "hover") then Q.Hub.Rail() end
    Q.Throttle("guideHeader", 0.1, function() GD:Refresh() end)
  end)

  frame.foot = T.Text(frame, 10, T.c.dim)
  frame.foot:SetPoint("BOTTOMLEFT", 10, 9)
  frame.foot:SetWordWrap(false)
  -- (user 2026-12-22: the big window - its Options page has the settings; without it: the options)
  frame.opt = T.Button(frame, L["Open"], 64, 18)
  frame.opt.tip = "The big window: today, your route, character, gear, dungeons, farming, professions, secrets and the options"
  frame.opt:SetPoint("BOTTOMRIGHT", -20, 6)
  frame.opt:SetScript("OnClick", function() GameTooltip:Hide(); if Q.Hub then Q.Hub.Flip2(Q.Hub.page) else Q:ShowOptions() end end)
  frame.list = T.Button(frame, L["Hide list"], 70, 18)
  frame.list:SetPoint("RIGHT", frame.opt, "LEFT", -4, 0)
  frame.list.tip = L["Hide or show the route list below the current step"]
  frame.list:SetScript("OnClick", function()
    g.hideList = not g.hideList
    GD:Refresh()
  end)
  -- pause (user 2026-12-13: a text button down here with Hide list and Options, not an icon up top): no
  -- route until you press it again - do your own thing; Questicus leads nowhere and leaves your quest tracker
  -- and map alone, EverArrow waits for what you pick yourself
  frame.pause = T.Button(frame, L["Pause"], 56, 18)
  frame.pause:SetPoint("RIGHT", frame.list, "LEFT", -4, 0)
  frame.pause:SetScript("OnClick", function()
    GameTooltip:Hide()
    P.SetPaused(not P.Paused())
  end)
  GD.pauseButton = frame.pause
  -- everything off, back to "What would you like to do today?"
  frame.stop = T.Button(frame, L["Stop"], 46, 18)
  frame.stop:SetPoint("RIGHT", frame.pause, "LEFT", -4, 0)
  frame.stop.tip = "Stop what you're doing and go back to the menu: what would you like to do today?"
  frame.stop:SetScript("OnClick", function() GameTooltip:Hide(); Q.Today.Stop() end)
  -- only the quests you have (user 2026-12-23: "we need an Your log button that puts it in unguided and just routes the user through
  -- the quests they have already in their quest log"); again: the whole route
  frame.mylog = T.Button(frame, "Your log", 60, 18)
  frame.mylog:SetPoint("RIGHT", frame.stop, "LEFT", -4, 0)
  frame.mylog.lit = false
  function frame.mylog:Light()
    local a, b = T.c.accent, T.c.bg2
    self.label:SetTextColor(unpack(self.lit and T.c.text or T.c.gold))
    if self.lit then self.bg:SetVertexColor(a[1] * 0.45, a[2] * 0.45, a[3] * 0.45, 1) else self.bg:SetVertexColor(b[1], b[2], b[3], b[4] or 1) end
    T.SetBorderColor(self, unpack(self.lit and a or T.c.line))
  end
  frame.mylog:HookScript("OnLeave", function(s) s:Light() end)
  frame.mylog:SetScript("OnClick", function() GameTooltip:Hide(); Q.Today.YourLog(not Q.Today.LogOnly()) end)
  -- the node filter (Gather.lua): only while "Gather herbs and ore along the way" is on - a small herb button, so
  -- the row still has room for More at the usual width (330)
  frame.gather = T.IconButton(frame, "Interface\\Icons\\INV_Misc_Herb_01", 18,
    "Which herb and ore nodes the way veers to, and how far.")
  frame.gather:SetPoint("RIGHT", frame.mylog, "LEFT", -4, 0)
  frame.gather:SetScript("OnClick", function()
    GameTooltip:Hide()
    if Q.Gather then Q.Gather.ShowFilter() end
  end)
  GD.rowReady = true                    -- (the bottom row is there: GD.MinWidth)
  frame.gather:Hide()
  frame.more = T.Button(frame, L["More"], 50, 18)
  frame.more:SetPoint("RIGHT", frame.mylog, "LEFT", -4, 0)
  frame.more.tip = L["Show more of the route (or drag the corner to make the window bigger and scroll)"]
  frame.more:SetScript("OnClick", function()
    g.next = (g.next or 3) >= 12 and 3 or 12
    GD:Refresh()
  end)
  frame.foot:SetPoint("RIGHT", frame.more, "LEFT", -6, 0)   -- (GD:Refresh: next to Pause when More is hidden)

  -- remember "closed" only when the player closed it: not while the whole UI is hidden
  -- (Alt+Z, cinematics, screenshots) and not while logging out or reloading
  frame:SetScript("OnHide", function()
    if GD.tucking or Q.loggingOut or not UIParent:IsShown() then return end
    -- (closed by you: the X, a command, a setting, Command Center's dock - all of those run through Questicus' or
    -- Command Center's code. Hidden by another addon's code: the setting stays on and the guide comes back, T-0034)
    local who = debugstack and tostring(debugstack(2, 8, 0)) or ""
    -- (the nearest addon in the call: one that hides it from its own hook on our Show has Questicus further back. No
    -- addon at all: a macro of yours)
    local by = who:match("AddOns[/\\]([^/\\]+)")
    if not by or by == "Questicus" or by == "CommandCenter" then
      g.shown = false
      return
    end
    GD.hiddenBy = who:gsub("\n", " < "):sub(1, 400)
    Q.After(0.5, function() GD.Guard() end)
  end)
  frame:SetScript("OnShow", function() g.shown = true; if Q.Tuck then Q.Tuck.Gone() end end)
  local acc = 0
  frame:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    -- on a flight path the distance isn't measured: "in flight" once, measured again when you land
    if Q.OnTaxi() then
      if not frame.inFlight then frame.inFlight = true; if cur and cur.info then cur.info:SetText(L["in flight"]) end end
      return
    end
    frame.inFlight = nil
    GD:RefreshDistance()
  end)
end

local function zoneName(p)
  local m = p and D:MapPos(p)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return info and info.name
end

function GD:RefreshDistance()
  if not frame or not frame:IsShown() then return end
  local p, st = GD:Target()
  if not p then cur.info:SetText(""); return end
  -- (inside a dungeon the game gives no position: EverArrow's way)
  if st and st.run then
    local y = Q.RunGuide.Yards(st)
    cur.info:SetText(y and y > 0 and L("about %d yd", y) or "")
    return
  end
  local here = D:PlayerPos()
  local d = D.Dist(here, p)
  local z = zoneName(p)
  if d >= D.FAR then
    cur.info:SetText((z and (z .. " - ") or "") .. L["another continent"])
  else
    cur.info:SetText(L("%d yd", math.floor(d)) .. (z and ("  -  " .. z) or ""))
  end
end

-- the icons in the title bar, from the right: { key, name }
-- (off by themselves while the side bar has the same things; your own choice goes first)
function GD.IconsOn()
  local v = Q.db.guide.icons
  if v ~= nil then return v and true or false end
  return Q.Hub == nil or Q.Hub.Bar() == "off"
end
-- (the side bar in the window, and the icons on a line of their own: under the title)
local function barH() return (Q.Hub and Q.Hub.BarH() or 0) + (GD.iconRow and 24 or 0) end
-- the route list hidden by you (never by where the icons are: user 2026-12-23, "can't see route steps")
local function noList() return Q.db.guide.hideList or false end
GD.ICONS = { { "clean", "Clean up quest log" }, { "dng", "Dungeons" }, { "zn", "Zones" }, { "ev", "Events" }, { "sx", "Secrets" }, { "gr", "Grind mode" }, { "gg", "Gear guide" } }
-- a button of the bottom row as wide as its words
function GD.Snug(b, least)
  local tw = b.label and b.label.GetStringWidth and b.label:GetStringWidth()
  b:SetWidth(math.max(least, type(tw) == "number" and not Q.Secret(tw) and math.floor(tw + 12.5) or 0))
end
-- how many bosses the dungeon of a step has, and how many are dead in this run
local function bossCount(s, area, name)
  if s.run then return s.run.dead or 0, s.run.all or 0 end
  local bt, done, total = Q.Bosses, 0, 0
  if not (bt and Q.Dungeons) then return 0, 0 end
  local dw = s.quests and s.quests[1] and (P.Meta(s.quests[1]) or {}).wing
  for _, e in ipairs(Q.Dungeons:List()) do
    -- (a wing: only that wing's bosses; a step in several wings: each of them)
    if (e.area == area or e.name == name or Q.Dungeons.Title(e) == name) and (not dw or not e.wing or e.wing == dw) then
      for _, b in ipairs(bt:List(e)) do total = total + 1; if bt:Killed(e.area, b.name) then done = done + 1 end end
    end
  end
  return done, total
end
-- how far a quest of the dungeon is: "0/6", or how many of its things are done
local function questLeft(id)
  local e = QS.log[id]
  if (e and e.complete) or (QS.IsDone and QS:IsDone(id)) then return c(good, L["done"]) end
  local o = e and e.objectives or {}
  if #o == 1 then
    local txt = o[1].text
    return type(txt) == "string" and not Q.Secret(txt) and txt:match("%d+/%d+") or ""
  end
  local n = 0
  for _, x in ipairs(o) do if x.finished then n = n + 1 end end
  return #o > 0 and n .. "/" .. #o or ""
end
GD.DUN_ROWS = 10                      -- that many quests at most (the box's tooltip and the details have all)
-- the step box for a dungeon (s), or for any other step (nil): the violet tile, where it is right under the name, then bosses and quests with
-- "Show" at the end of the line, then the quests. GD.dunTop = how far down that goes
function GD.DungeonLook(s, area, name)
  local on = s ~= nil
  cur.tile:SetShown(on)
  T.SetBorderColor(cur, T.c.accent[1], T.c.accent[2], T.c.accent[3], 0.45)      -- (the look may have changed)
  cur.icon:SetAlpha(on and 0 or 1)
  cur.num:SetShown(not on)
  local parts, quests = {}, {}
  if on then
    local done, total = bossCount(s, area, name)
    if total > 0 then parts[1] = done > 0 and L("%d of %d bosses", done, total) or total == 1 and L["1 boss"] or L("%d bosses", total) end
    quests = not s.run and s.quests or quests
    local n, over = #quests, 0
    for _, id in ipairs(quests) do
      local e = QS.log[id]
      if (e and e.complete) or (QS.IsDone and QS:IsDone(id)) then over = over + 1 end
    end
    if n > 0 then parts[#parts + 1] = over > 0 and L("%d of %d quests done", over, n) or n == 1 and L["1 quest"] or L("%d quests", n) end
    -- (a step of the run itself with its own picture: that one)
    local own = s.run and cur.art ~= Q.MEDIA .. "i_dungeon"
    T.Pic(cur.tile.icon, own and cur.art or Q.MEDIA .. "i_dungeon", 20)
    cur.tile.icon:SetVertexColor(own and 1 or 0.8, own and 1 or 0.65, 1, 1)
  end
  cur.sum:SetText(table.concat(parts, "    "))
  cur.sum:SetShown(#parts > 0)
  cur.fold:SetShown(#quests > 0)
  cur.info:ClearAllPoints(); cur.obj:ClearAllPoints(); cur.up:ClearAllPoints()
  GD.dunTop = nil
  local shown = 0
  if on then
    cur.info:SetPoint("TOPLEFT", cur.text, "BOTTOMLEFT", 0, -2)
    local y = 8 + math.max(28, (cur.text:GetStringHeight() or 14) + 2 + 13) + 7
    if #parts > 0 then
      cur.sum:ClearAllPoints()
      cur.sum:SetPoint("TOPLEFT", 8, -y)
      if #quests > 0 then
        cur.fold.label:SetText(Q.db.guide.dunOpen and L["Hide"] or L["Show"])
        local w = cur.fold.label:GetStringWidth()
        cur.fold:SetWidth(math.max(34, type(w) == "number" and not Q.Secret(w) and math.floor(w + 6.5) or 0))
        cur.fold:ClearAllPoints(); cur.fold:SetPoint("TOPRIGHT", -8, 3 - y)
        cur.sum:SetPoint("RIGHT", cur.fold, "LEFT", -6, 0)
      else
        cur.sum:SetPoint("RIGHT", -8, 0)
      end
      y = y + 18
    end
    if Q.db.guide.dunOpen and #quests > 0 then
      -- (one more than fits: that one's line says how many)
      shown = #quests > GD.DUN_ROWS and GD.DUN_ROWS - 1 or #quests
      for i = 1, shown do
        local r = cur.rows[i]
        if not r then
          r = { mark = T.Text(cur, 11, T.c.gold), name = T.Text(cur, 11, T.c.text), left = T.Text(cur, 11, T.c.dim) }
          r.mark:SetText("!"); r.name:SetWordWrap(false); r.left:SetWordWrap(false); r.left:SetJustifyH("RIGHT")
          cur.rows[i] = r
        end
        local id = quests[i]
        r.name:SetText((s.titles and s.titles[i]) or (QS:Info(id) or {}).title or L("Quest %d", id))
        r.left:SetText(questLeft(id))
        r.mark:ClearAllPoints(); r.mark:SetPoint("TOPLEFT", 11, -y)
        r.left:ClearAllPoints(); r.left:SetPoint("TOPRIGHT", -8, -y)
        r.name:ClearAllPoints(); r.name:SetPoint("TOPLEFT", 20, -y); r.name:SetPoint("RIGHT", r.left, "LEFT", -6, 0)
        y = y + 16
      end
      if shown < #quests then
        cur.rest:SetText(L("and %d more", #quests - shown))
        cur.rest:ClearAllPoints(); cur.rest:SetPoint("TOPLEFT", 20, -y)
        y = y + 16
      end
    end
    cur.obj:SetPoint("TOPLEFT", 8, -y)
    cur.up:SetPoint("TOPLEFT", cur.obj, "BOTTOMLEFT", 0, -3)
    GD.dunTop = y
  else
    cur.obj:SetPoint("TOPLEFT", cur.text, "BOTTOMLEFT", 0, -4)
    cur.info:SetPoint("TOPLEFT", cur.obj, "BOTTOMLEFT", 0, -4)
    cur.up:SetPoint("TOPLEFT", cur.info, "BOTTOMLEFT", 0, -3)
  end
  cur.obj:SetPoint("RIGHT", -8, 0); cur.up:SetPoint("RIGHT", -8, 0)
  for i, r in ipairs(cur.rows) do for _, f in pairs(r) do f:SetShown(i <= shown) end end
  cur.rest:SetShown(shown > 0 and shown < #quests)
end
-- Group finder, Skip and Map of a dungeon step fill the row; every other step has them at the right, as wide as their words
function GD.DungeonButtons()
  local s = P.steps and P.steps[GD.focus]
  local on = cur.lfg:IsShown() and s ~= nil and GD.DungeonOf(s) ~= nil
  if not on then cur.map:SetWidth(46) return end
  local w = frame:GetWidth()
  if type(w) ~= "number" or Q.Secret(w) then return end
  local row = { cur.map }
  if cur.skip:IsShown() then row[2] = cur.skip end
  row[#row + 1] = cur.lfg
  local need = 4 * (#row - 1)
  for i, b in ipairs(row) do GD.Snug(b, i == #row and 84 or 46); need = need + b:GetWidth() end
  -- (the voice button of Spoken stands at the left)
  local room = w - 16 - 12 - (Q.Spoken and Q.Spoken.GuideButton and Q.Spoken.GuideButton() and 22 or 0)
  local more = math.max(0, math.floor((room - need) / #row))
  for _, b in ipairs(row) do b:SetWidth(b:GetWidth() + more) end
end
-- level 60: the endgame percentage in the title bar instead of a level that's done, and the menu (Today.lua) in place of the
-- route until you choose something. true = the menu is drawn, nothing else to draw
-- what the line over the step says: { kind, text, leave = the button, long = where there's room, fn, still = asks first }; nil: no line
function GD.ModeLine()
  local MO, SU = Q.Modes, Q.Setup
  -- (a question just answered: ten seconds to take it back)
  local u = SU.UndoShown()
  if u then return { kind = "undo", text = u.text, leave = "Undo", tip = L["The way it was before"], fn = SU.Undo } end
  local n = MO.Now()
  if n then
    local still = MO.Still() ~= nil
    if n.strip and not still then return nil end          -- (a farm has a strip of its own)
    local back = L("Back to %s", MO.Name())
    return { kind = n.key, text = still and L("Still on it? %s", n.text) or n.text, leave = still and "Back" or n.leave,
      long = still and back or n.key == "dungeon" and "Leave dungeon mode" or n.key ~= "pause" and back or nil, tip = back, fn = MO.Back, still = still }
  end
  if MO.UndoShown() then return { kind = "undo", text = L("Now %s. Your route is new.", MO.Name()), leave = "Undo", tip = L("Back to %s", MO.Name(MO.undo.from)), fn = MO.Undo } end
end
local PURPLE, SAND = { 0.75, 0.45, 1, 0.9 }, { 0.79, 0.62, 0.28, 0.9 }
local KINDS = { dungeon = Q.MEDIA .. "i_dungeon", pause = "Interface\\Icons\\Spell_Nature_TimeStop", follow = "Interface\\Icons\\Ability_Hunter_MarkedForDeath", grind = Q.MEDIA .. "p_farm",
  farm = Q.MEDIA .. "p_farm", secrets = "Interface\\Icons\\INV_Misc_Book_11", event = "Interface\\Icons\\INV_Misc_Gift_01", undo = Q.MEDIA .. "i_questicus" }
-- the whole name goes first; the button says it all where there's room, else just "Leave"
function GD.ModeBar()
  local b = frame.modebar
  local o = b.look
  if not b:IsShown() or not o then return end
  local c = o.kind == "dungeon" and PURPLE or SAND
  b.bg:SetVertexColor(c[1] * 0.73, c[2] * 0.67, c[3] * 0.85, 0.2)
  T.SetBorderColor(b, c[1], c[2], c[3], c[4])
  T.Pic(b.icon, KINDS[o.kind], 14)
  b.name:SetText(o.text)
  b.yes:SetShown(o.still == true)
  GD.Snug(b.yes, 34)
  b.name:SetPoint("RIGHT", o.still and b.yes or b.leave, "LEFT", -8, 0)
  local more = o.still and b.yes:GetWidth() + 4 or 0
  local measure = b.name.GetUnboundedStringWidth or b.name.GetStringWidth
  local tw = measure and measure(b.name)
  tw = type(tw) == "number" and not Q.Secret(tw) and tw or 120
  b.leave.tip = o.tip
  b.leave:SetText(o.long or o.leave)
  GD.Snug(b.leave, 44)
  if o.long and 27 + tw + 8 + more + b.leave:GetWidth() + 3 > (frame:GetWidth() or WIDTH) - 16 then
    b.leave:SetText(o.leave)
    GD.Snug(b.leave, 44)
  end
end
-- a moment after a paint: is dungeon mode's bar there, and the step box where it belongs? Else both are put right; a bar that stays away
-- gives its room back until the mode changes. What was found is noted in QuesticusDB.uiDebug.guideTop (user 2026-12-24: "step spaced a
-- little too far down from top", with the bar's room left empty)
function GD.CheckTop()
  if not frame or not frame:IsVisible() or not cur:IsVisible() then return end
  local b = frame.modebar
  local function n(v) return type(v) == "number" and not Q.Secret(v) and v or nil end
  local ft, ct, bt, bh = n(frame:GetTop()), n(cur:GetTop()), n(b:GetTop()), n(b:GetHeight())
  if not ft or not ct then return end
  local off = ft - ct
  local lost = GD.barFor ~= nil and GD.barGone ~= GD.barFor and (not b:IsVisible() or not bt or not bh or bh < 10)
  if not lost then GD.barLost = nil; if math.abs(off - (GD.top or 34)) <= 1.5 then return end end
  Q.db.uiDebug = Q.db.uiDebug or {}
  Q.db.uiDebug.guideTop = { t = time and time() or 0, off = off, top = GD.top, mode = Q.char.dmode, shown = b:IsShown(), visible = b:IsVisible(), bar = bt,
    height = bh, level = b:GetFrameLevel(), run = Q.RunWindow and Q.RunWindow.shown or false, scale = frame:GetEffectiveScale() }
  if lost then
    GD.barLost = (GD.barLost or 0) + 1
    if GD.barLost > 1 then GD.barGone, GD.barLost = GD.barFor, nil end
    GD:Refresh()
  else
    cur:ClearAllPoints()
    cur:SetPoint("TOPLEFT", 8, -(GD.top or 34)); cur:SetPoint("RIGHT", -8, 0)
  end
end
function GD.Endgame(w)
  local TD = Q.Today
  local on = TD and TD.On() or false
  if TD and TD.Level() and not P.Paused() then
    -- (the same number as in the big window: everything there is to do, Complete.lua)
    local p = Q.Complete and Q.Complete.Part()
    local n = p and math.floor(p * 100)
    frame.lvl:SetText(n and (w >= 400 and L("Endgame %d%%", n) or n .. "%") or "")
    frame.xp:SetValue(p or 0)
  end
  local h = TD and TD.Draw(frame, on, 34 + barH())
  cur:SetShown(not on)
  frame.scroll:SetShown(not on and not noList())
  frame.prev:SetShown(not on)
  frame.list:SetShown(not on)
  frame.pause:SetShown(not on)
  if on then frame.stop:Hide() end
  frame.pause:SetPoint("RIGHT", frame.list:IsShown() and frame.list or frame.opt, "LEFT", -4, 0)
  frame.mylog:SetPoint("RIGHT", frame.pause:IsShown() and frame.pause or frame.opt, "LEFT", -4, 0)
  frame.mylog:SetShown(on and not P.Syncing())
  GD.menuH = h
  -- the strip of a farm: above the step
  local s = not on and Q.Farm and Q.Farm.Strip() or nil
  frame.strip:SetShown(s ~= nil)
  -- dungeon mode's bar: above both
  local line = not on and GD.ModeLine() or nil
  frame.modebar.look = line or false
  local dm = line and line.kind .. line.text or nil
  GD.barFor = dm
  if GD.barGone ~= dm then GD.barGone = nil end
  if GD.barGone then dm = nil end
  frame.modebar:SetShown(dm ~= nil)
  local y = 34 + barH()
  if dm then
    frame.modebar:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -y); frame.modebar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -y)
    GD.ModeBar()
    y = y + 30
  end
  GD.top = (s and 44 or 0) + y
  frame.strip:SetPoint("TOPLEFT", 8, -y); frame.strip:SetPoint("TOPRIGHT", -8, -y)
  cur:SetPoint("TOPLEFT", 8, -GD.top)
  if s then
    frame.strip.item = s.item
    T.Pic(frame.strip.icon, s.icon, 28); frame.strip.name:SetText(s.name); frame.strip.sub:SetText(s.sub); frame.strip.bar:SetValue(s.part)
  end
  Q.Throttle("guidetop", 0.1, GD.CheckTop)
  if not on then return false end
  frame.more:Hide(); frame.gather:Hide()
  frame.foot:SetText("")
  GD.shownRows, GD.foldKey = 0, nil
  GD:Layout()
  Q:Send("QC_TARGET_CHANGED")
  return true
end
function GD:Refresh()
  if not frame then
    -- the guide is closed, but the arrow and pins still follow the route
    Q:Send("QC_TARGET_CHANGED")
    return
  end
  -- (inside a dungeon this window is the run's: bosses, clock, loot and the next steps - RunWindow.lua)
  if Q.RunWindow and Q.RunWindow.Draw() then
    if GD.focus > #(P.steps or {}) then GD.focus = 1 end
    Q:Send("QC_TARGET_CHANGED")
    return
  end
  if frame.prev then
    local ps = P.prevStep
    frame.prev.text:SetText(ps and (Q.Color(T.HEX.good, L["Last step: "]) .. GD.StepText(ps, true)) or "")
  end
  -- (what runs is on the button beside the name and in the line over the step)
  local name = Q.Color(T.HEX.accent, "Questicus")
  if GD.nameIs ~= name then GD.nameIs = name; frame.title:SetText(name) end
  GD.ModeButton()
  if GD.PortalSpin then GD.PortalSpin() end
  if GD.SecretsTint then GD.SecretsTint() end
  if GD.GrindTint then GD.GrindTint() end
  if GD.GearButton then GD.GearButton() end
  if frame.pause then
    -- (says what a click does: "Pause" while the route runs, "Go on" while paused; sized to its label)
    local on = P.Paused()
    frame.pause:SetText(on and "Go on" or "Pause")
    GD.Snug(frame.pause, 46); GD.Snug(frame.stop, 40)
    frame.pause.tip = on and "Paused: Questicus and EverArrow lead nowhere until you pick something yourself: a quest, a map pin or a /way. Click to go on."
      or "Stops the route and clears the arrow until you press it again. Meanwhile EverArrow only leads to what you pick yourself: a quest, a map pin or a /way."
  end
  do
    local only = Q.Today.LogOnly()
    -- (lit while it's on)
    frame.mylog.lit = only
    frame.mylog:Light()
    GD.Snug(frame.mylog, 46); GD.Snug(frame.opt, 44)
    frame.mylog.tip = only and "The route only follows the quests in your log. Click: new quests to pick up as well."
      or "Unguided: the route only does and hands in the quests in your log, nothing new to pick up."
  end
  if GD.EventIcon then GD.EventIcon() end
  if Q.Hub then Q.Hub.Rail() end
  local steps = P.steps or {}
  local lv = Q.player.level
  local xp, max = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 1
  local ttl = Q.Details and Q.Details:TimeToLevel()
  local w = frame:GetWidth() or WIDTH
  local full = L("Level %d  %d%%", lv, math.floor(xp / math.max(1, max) * 100)) ..
    (ttl and "  -  " .. L("%s to %d", ttl, lv + 1) or "")
  -- narrow window: just the level and %, then only the %
  local mid, short = L("Lv %d  %d%%", lv, math.floor(xp / math.max(1, max) * 100)), ("%d%%"):format(math.floor(xp / math.max(1, max) * 100))
  frame.lvl:SetText(w >= 330 and full or (w >= 280 and mid or short))
  -- (what really fits between the title and the buttons)
  local room = frame.lvl:GetWidth()
  if type(room) == "number" and room > 0 and frame.lvl.GetUnboundedStringWidth then
    for _, txt in ipairs({ full, mid, short }) do
      frame.lvl:SetText(txt)
      if (frame.lvl:GetUnboundedStringWidth() or 0) <= room + 1 then break end
    end
  end
  -- (paused: says so first - it's what changes what the guide shows)
  if P.Paused() then frame.lvl:SetText(Q.Color(T.HEX.gold, L["Paused"])) end
  frame.xp:SetValue(xp / math.max(1, max))
  -- level 60 with nothing chosen: "What would you like to do today?" where the route usually is
  if GD.Endgame(w) then return end
  if GD.focus > #steps then GD.focus = 1 end
  local s = steps[GD.focus]
  if not s then
    T.Pic(cur.icon, ICON.explore, 28, true)
    cur.num:SetText("")
    GD.DungeonLook(nil)
    if D.old then
      cur.text:SetText(L["ForeverDB needs an update."])
      cur.obj:SetText(L["This ForeverDB has no quest details yet. Update it on CurseForge."])
    elseif not D:Ready() then
      cur.text:SetText(L["ForeverDB is not installed."])
      cur.obj:SetText(L["Questicus needs the ForeverDB addon for its quest data."])
    elseif not Q.char.surveyDone then
      cur.text:SetText(L["Pick how you want to level to start."])
      cur.obj:SetText(L["/qc setup"])
    elseif Q.Planner.Paused and Q.Planner.Paused() then
      cur.text:SetText(L["Route paused."])
      cur.obj:SetText(L["EverArrow waits for you: click a quest, put a pin on the map or type /way and it leads you there. Press the pause button again (or /qc pause) to go on."])
    elseif Q.Planner.Unguided and Q.Planner.Unguided() then
      cur.text:SetText(L["Unguided: no quests in your log to follow."])
      cur.obj:SetText(L["Pick up quests yourself, or turn unguided off (/qc unguided)."])
    else
      cur.text:SetText(L["No quests to route right now."])
      cur.obj:SetText(L["Try a wider level range in /qc options, or /qc unskip."])
    end
    cur.up:SetText("")
    cur.upItem = nil
    cur.upBtn:Hide()
    cur.skip:Hide(); cur.map:Hide()
    if cur.more then cur.more:Hide() end; GD.foldKey = nil
    cur.obj:SetHeight(0)
    if cur.obj.SetMaxLines then cur.obj:SetMaxLines(0) end
  else
    cur.art, GD.iconFor = stepIcon(s), s
    T.Pic(cur.icon, cur.art, 28, true)
    cur.num:SetText(GD.focus == 1 and "NOW" or ("#" .. GD.focus))
    cur.text:SetText(GD.StepText(s, nil, true))
    local dArea, dName = GD.DungeonOf(s)
    local esc = not dArea and GD.EscortOf(s)
    local open = Q.db.guide.dunOpen
    local lines = s.type == "complete" and (dArea and {} or objectiveLines(s)) or {}
    -- (a farm's step: the bosses of the day, what a kill gives)
    for _, l in ipairs(s.type == "task" and s.task and s.task.lines or {}) do lines[#lines + 1] = l end
    -- a run step: the hand-ins / pick-ups at NPCs inside the dungeon (always shown - the run's own list
    -- folds away): the ones before the run first, the ones after it last
    if s.inside then
      local pre, post, all = {}, {}, {}
      for _, part in ipairs(s.inside) do
        local icon = part.step.type == "turnin" and T.PicText(ICON.turnin, 12) .. " "
          or T.PicText(ICON.accept, 12) .. " "
        local ln = "  " .. icon .. GD.StepText(part.step)
        local to = part.before and pre or post
        to[#to + 1] = ln
        -- an escort picked up in there (Willix, Kernobee, Belnistrasz): it starts when you accept it
        if part.step.type == "accept" and GD.EscortOf(part.step) then
          to[#to + 1] = c("5cff6a", "     " .. L["Escort: "]) .. c(dim,
            L["it starts when you accept it - be ready to follow and keep them alive. Questicus asks first."])
        end
      end
      for _, x in ipairs(pre) do all[#all + 1] = x end
      for _, x in ipairs(lines) do all[#all + 1] = x end
      for _, x in ipairs(post) do all[#all + 1] = x end
      lines = all
    end
    GD.DungeonLook(dArea and s or nil, dArea, dName)
    if esc then
      -- an escort: it says so in green, and asks before it starts (Auto.lua)
      lines[#lines + 1] = c("5cff6a", "  " .. L["Escort: "]) .. c(dim, s.type == "accept"
        and L["it starts when you accept it - be ready to follow and keep them alive. Questicus asks first."]
        or L["stay close and keep them alive until they're safe."])
    end
    if s.type == "boat" then
      lines[#lines + 1] = c(dim, "  " .. L("Board at %s - it lands at %s", c(white, (s.from and s.from.place and L[s.from.place]) or L["the docks"]) .. "|cff" .. dim,
        c(white, L[(s.to and s.to.place) or s.toName or ""])))
      lines[#lines + 1] = c(dim, "  " .. L["Wait on the platform / dock until it arrives, then get on; the route carries on where it lands."])
    end
    -- items you put together for a quest (qx 21): "Combine A + B -> C"
    for _, id in ipairs((s.type == "complete" and (open or not dArea)) and s.quests or {}) do
      local combine = Q.Bosses and Q.Bosses.CombineText and Q.Bosses.CombineText(id)
      if combine then lines[#lines + 1] = c(T.HEX.gold, "  " .. L["Combine: "]) .. combine end
    end
    -- hand-checked tip for where you are going (ForeverDB fixes.json), e.g. "stands in the murloc hut"
    local tp = GD:Target()
    local note = tp and D:Note(tp.key)
    if not note and s.type == "complete" then
      for _, id in ipairs(s.quests) do
        local m = P.Meta(id)
        for _, l in ipairs(m and m.lines or {}) do note = note or D:Note(l.from or l.key) end
      end
    end
    if dArea and not open then note = nil end
    if note then lines[#lines + 1] = c(T.HEX.accent, "  " .. L["Tip: "]) .. c(dim, note) end
    -- the author's notes for this step (AuthorNotes.lua)
    for _, n in ipairs(Q.Author and Q.Author:NotesFor(s) or {}) do
      lines[#lines + 1] = c(T.HEX.gold, "  " .. L["Note: "]) .. c(T.HEX.white, n)
    end
    local way = GD:OnTheWay(s)
    if #way > 0 then
      lines[#lines + 1] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:12|t " ..
        c(T.HEX.gold, L["On the way: "]) .. table.concat(way, ", ") .. c(dim, " " .. L["(marked X)"])
    end
    if s.unknown and not GD:Target() then
      lines[#lines + 1] = c(dim, "  " .. L["(no map spot for this one yet - check the quest text)"])
    end
    if s.type == "turnin" and s.quests[1] and not QS.log[s.quests[1]] then
      lines = { c(dim, "  " .. L["(not in your quest log)"]) }
    end
    -- (near the top: the rest folds away when it gets long; after the line that says what to do)
    local port = GD.PortTip(s, GD.focus)
    if port then table.insert(lines, (s.type == "complete" or TRAVEL[s.type]) and #lines > 0 and 2 or 1, c(T.HEX.accent, "  " .. L["Tip: "]) .. c(T.HEX.white, port)) end
    local inside = GD.InsideTip(s)
    if inside then table.insert(lines, 1, c(T.HEX.accent, "  " .. L["Tip: "]) .. c(T.HEX.white, inside)) end
    -- (a class quest whose chain asks for things: known before you take it)
    local ask = Q.ClassNeeds.Tip(s) or Q.QuestNeeds.Tip(s)
    if ask then lines[#lines + 1] = c(T.HEX.accent, "  " .. L["Tip: "]) .. c(T.HEX.white, ask) end
    cur.obj:SetText(table.concat(lines, "\n"))
    -- too much text: show the first few lines, the arrow under them opens the rest (for this step)
    local fkey = s.key or (tostring(s.type) .. ":" .. tostring(s.quests and s.quests[1] or s.item or ""))
    if cur.obj.SetMaxLines then cur.obj:SetMaxLines(0) end
    cur.obj:SetHeight(0)
    local full = cur.obj:GetStringHeight() or 0
    -- (a numbered guide stays whole)
    local long = full > GD.FOLD_H + 8 and not (s.stop and s.stop.guide)
    local unfolded = long and GD.unfold == fkey
    if long and not unfolded then
      if cur.obj.SetMaxLines then
        cur.obj:SetMaxLines(GD.FOLD_LINES)
      else
        local short = {}
        for k = 1, math.min(#lines, GD.FOLD_LINES) do short[k] = lines[k] end
        cur.obj:SetText(table.concat(short, "\n") .. " ...")
      end
      cur.obj:SetHeight(GD.FOLD_H)
    end
    GD.foldH = (long and not unfolded) and GD.FOLD_H or nil
    GD.foldKey = fkey
    cur.more:SetShown(long)
    cur.more.t:SetTexture(unfolded and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
    -- (not one of "+0.0 points")
    local up = s.upgrade and (tonumber(s.upgrade.gain) or 0) >= 0.05 and s.upgrade or nil
    cur.up:SetText(up and (L["Upgrade: "] .. itemText(up.item) .. "  " .. Q.Gear.Points(up.gain)) or "")
    cur.upItem = up and up.item or (s.type == "buy" and s.item) or nil
    if not up and cur.upItem then cur.up:SetText(L["Why it's an upgrade"]) end
    cur.upBtn:SetShown(cur.upItem ~= nil)
    cur.skip:SetText(GD.SkipLabel(s)); GD.Snug(cur.skip, 46)
    cur.skip.tip = GD.SkipTip(s)
    cur.skip:SetShown(GD.CanSkip(s)); cur.map:Show()
  end
  -- layout of the current box
  if not GD.foldKey then GD.foldH = nil end
  local h = 14 + math.max(28, (cur.text:GetStringHeight() or 14) + (GD.foldH or cur.obj:GetStringHeight() or 0) + 22 +
    ((cur.up:GetText() or "") ~= "" and 16 or 0))
  -- (a dungeon: the arrow of a long text has a line of its own over the buttons, they fill the row)
  if GD.dunTop then
    local ot = cur.obj:GetText() or ""
    h = GD.dunTop + (ot ~= "" and (GD.foldH or cur.obj:GetStringHeight() or 0) + 4 or 0) + ((cur.up:GetText() or "") ~= "" and 16 or 0) + (cur.more:IsShown() and 14 or 0) + 10
  end
  cur.more:ClearAllPoints(); cur.more:SetPoint("BOTTOM", 0, GD.dunTop and 24 or 6)
  cur:SetHeight(h + 18)
  cur.map:SetPoint("BOTTOMRIGHT", -6, 5)
  cur.skip:ClearAllPoints()
  cur.skip:SetPoint("RIGHT", cur.map, "LEFT", -4, 0)
  local fs = steps[GD.focus]
  cur.hs:SetShown(fs ~= nil and fs.type == "hearth")
  -- (its own two buttons: a hearth is done where you stand, there's nothing to show on the map)
  if fs and fs.type == "hearth" then
    GD.Snug(cur.hs, 90)
    cur.map:Hide()
    cur.skip:ClearAllPoints(); cur.skip:SetPoint("BOTTOMRIGHT", -6, 5)
  end
  cur.hs:ClearAllPoints()
  cur.hs:SetPoint("RIGHT", cur.skip, "LEFT", -4, 0)
  local runStep = steps[GD.focus] and GD.DungeonOf(steps[GD.focus])
  cur.lfg:SetShown(runStep ~= nil and Q.LFG ~= nil and not fs.run)
  cur.lfg:ClearAllPoints()
  cur.lfg:SetPoint("RIGHT", cur.skip:IsShown() and cur.skip or cur.map, "LEFT", -4, 0)
  GD.DungeonButtons()
  if Q.Spoken then Q.Spoken.DressGuide() end
  -- the route list: every step after the current one when the window was sized by hand (it
  -- scrolls), otherwise the next few (More) and the window grows to fit
  local g = Q.db.guide
  local hide = noList()
  local n = hide and 0 or (g.h and #steps or (g.next or 3))
  local shown = 0
  for i = 1, n do
    local idx = i + (GD.focus == 1 and 1 or 0)
    if GD.focus ~= 1 and i == 1 then idx = 1 end
    if GD.focus ~= 1 and idx >= GD.focus and i > 1 then idx = i + 1 end
    local st = steps[idx]
    local r = rows[i]
    if st then
      if not r then r = newRow(frame.next); rows[i] = r end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", frame.next, "TOPLEFT", 0, -(i - 1) * 20)
      r:SetPoint("RIGHT", frame.next, "RIGHT", -6, 0)
      r.index = idx
      T.Pic(r.icon, stepIcon(st), 14, true)
      local dRow = GD.DungeonOf(st)
      r.icon:SetVertexColor(dRow and 0.85 or 1, dRow and 0.65 or 1, 1, 1)
      r.text:SetText(c(dim, idx .. ". ") .. GD.StepText(st, true))
      -- same colours as the map: next = gold, after that = violet
      local k = idx - GD.focus + 1
      local col = Q.Pins and Q.Pins.COLORS and Q.Pins.COLORS[k]
      if col and k > 1 then r.stripe:SetVertexColor(col[1], col[2], col[3], 1); r.stripe:Show() else r.stripe:Hide() end
      r.wanted = true                   -- (shown when it's inside the list's area: sc:Window)
      shown = i
    elseif r then
      r.wanted = nil
      r:Hide()
    end
  end
  for i = n + 1, #rows do rows[i].wanted = nil; rows[i]:Hide() end
  GD.shownRows = shown
  -- the route moved on (or was worked out again): the list starts at the next step, not where it
  -- was scrolled to before
  local first = rows[1] and rows[1].wanted and rows[1].index or nil
  local topKey = tostring(GD.focus) .. ":" .. tostring(first and steps[first] and W_KEY(steps[first]) or "")
  if topKey ~= GD.listTop then GD.listTop = topKey; frame.scroll.byHand = nil end
  frame.list:SetText(hide and L["Show list"] or L["Hide list"])
  GD.Snug(frame.list, 56); GD.Snug(frame.more, 40)
  -- the bottom row (Options, Hide list, Pause, Nodes, More): More only with a route to show more of and room for it -
  -- a narrow window would push it past the left edge
  if frame.sizing ~= true and (frame:GetWidth() or 0) < GD.Width() then frame:SetWidth(GD.Width()) end
  local fw = frame:GetWidth() or WIDTH
  -- (what the row takes: margins 10 + 20, Options, Hide list, Pause - then Nodes when it fits, then More with
  -- some room to spare, as before: 300 at the usual widths)
  -- (everything fits when the buttons stand a little closer: so they do)
  local gp = 4
  do
    local sum = 30 + (frame.opt:GetWidth() or 64)
    local n = 0
    for _, b in ipairs({ frame.list, frame.pause, frame.stop, frame.mylog, frame.more }) do sum = sum + (b:GetWidth() or 60); n = n + 1 end
    if sum + n * 4 > fw and sum + n * 2 <= fw then gp = 2 end
  end
  local function bw(b, d) return (b:GetWidth() or d) + gp end
  local need = 10 + 20 + (frame.opt:GetWidth() or 64) + bw(frame.list, 70) + bw(frame.pause, 56)
  local stopOn, listOn = Q.Today.CanStop(), true
  if stopOn then
    need = need + bw(frame.stop, 46)
    -- (a narrow window: "Hide list" makes room for it)
    if need > fw then listOn = false; need = need - bw(frame.list, 70) end
  end
  frame.stop:SetShown(stopOn)
  -- (no room for it in a narrow window: it's in the Menu at the top too)
  local logOn = not P.Syncing() and fw >= need + bw(frame.mylog, 60)
  -- (while it's on it's always there to switch it off: "Hide list" makes room)
  if not logOn and not P.Syncing() and Q.Today.LogOnly() then
    logOn = true
    if listOn then listOn = false; need = need - bw(frame.list, 70) end
  end
  frame.list:SetShown(listOn)
  frame.list:SetPoint("RIGHT", frame.opt, "LEFT", -gp, 0)
  frame.pause:SetPoint("RIGHT", listOn and frame.list or frame.opt, "LEFT", -gp, 0)
  frame.stop:SetPoint("RIGHT", frame.pause, "LEFT", -gp, 0)
  local beside = stopOn and frame.stop or frame.pause
  frame.mylog:SetPoint("RIGHT", beside, "LEFT", -gp, 0)
  frame.mylog:SetShown(logOn)
  if logOn then need = need + bw(frame.mylog, 60) end
  local gatherOn = Q.Gather and Q.Gather.On() and Q.Gather.Can() and fw >= need + bw(frame.gather, 18) or false
  frame.gather:SetShown(gatherOn)
  if gatherOn then need = need + bw(frame.gather, 18) end
  local moreOn = not hide and not g.h and not P.Paused() and fw >= need + bw(frame.more, 50) + (stopOn and 0 or 14)
  frame.more:SetShown(moreOn)
  frame.more:ClearAllPoints()
  local last = logOn and frame.mylog or beside
  frame.gather:ClearAllPoints(); frame.gather:SetPoint("RIGHT", last, "LEFT", -gp, 0)
  frame.more:SetPoint("RIGHT", gatherOn and frame.gather or last, "LEFT", -gp, 0)
  local leftmost = moreOn and frame.more or (gatherOn and frame.gather or last)
  frame.foot:ClearAllPoints()
  frame.foot:SetPoint("BOTTOMLEFT", 10, 9)
  frame.foot:SetPoint("RIGHT", leftmost, "LEFT", -6, 0)
  -- the footer: the long line when it fits, else just the steps, else nothing (never cut off)
  local room = fw - 10 - 6 - 20 - (frame.opt:GetWidth() or 64) - 4 - (listOn and bw(frame.list, 70) or 0)
    - (frame.pause:GetWidth() or 56) - (stopOn and bw(frame.stop, 46) or 0) - (moreOn and (4 + (frame.more:GetWidth() or 50)) or 0)
    - (gatherOn and (4 + (frame.gather:GetWidth() or 18)) or 0) - (logOn and bw(frame.mylog, 60) or 0)
  local foot = ""
  if #steps > 0 then
    foot = L("%d steps - about level %d by the end", #steps, P.endLevel or lv)
    -- (the text's own width: GetStringWidth stops at the width the anchors give the line)
    local fs = frame.foot
    local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
    fs:SetText(foot)
    local tw = measure and measure(fs) or 0
    if tw > room then
      foot = L("%d steps", #steps)
      fs:SetText(foot)
      tw = measure and measure(fs) or 0
      if tw > room then foot = "" end
    end
  end
  frame.foot:SetText(foot)
  GD:Layout()
  -- (again: under or above the guide goes by its new height)
  if Q.Hub and Q.Hub.Bar() == "hover" then Q.Hub.Rail() end
  GD:RefreshDistance()
  Q:Send("QC_TARGET_CHANGED")
end

-- never smaller than what it shows needs (user 2026-12-28: "Make the minimum size allowed ... like this so all buttons can be displayed
-- properly"): the whole row at the bottom beside each other, in every language, and three lines of the list
function GD.MinWidth()
  if not (frame and GD.rowReady) then return WIDTH end
  local sum = 10 + 20 + (frame.opt:GetWidth() or 64)
  for _, b in ipairs({ frame.list, frame.pause, frame.stop, frame.mylog }) do sum = sum + 4 + (b:GetWidth() or 60) end
  if Q.Gather and Q.Gather.On() and Q.Gather.Can() then sum = sum + 4 + (frame.gather:GetWidth() or 18) end
  if type(sum) ~= "number" or Q.Secret(sum) then return WIDTH end
  return math.max(WIDTH, math.min(560, math.ceil(sum)))
end
function GD.Width() return math.max(Q.db.guide.w or WIDTH, GD.MinWidth()) end
local minH = 140
function GD.Bounds(h)
  if not frame then return end
  minH = h and math.floor(math.max(140, math.min(900, h))) or minH
  local w = GD.MinWidth()
  if frame.SetResizeBounds then frame:SetResizeBounds(w, minH, 800, 1000)
  elseif frame.SetMinResize then frame:SetMinResize(w, minH); frame:SetMaxResize(800, 1000) end
end
-- window size: automatic (fits the current step + the next few) unless resized by hand
function GD:Layout()
  if not frame or Q.RunWindow and Q.RunWindow.shown then return end
  local g = Q.db.guide
  if GD.menuH then
    GD.Bounds(34 + barH() + GD.menuH + 30)
    if frame.sizing ~= true then
      frame:SetWidth(GD.Width())
      frame:SetHeight(34 + barH() + GD.menuH + 30)
    end
    return
  end
  local shown = GD.shownRows or 0
  local fixed = (GD.top or 34) + (cur:GetHeight() or 60) + 8 + 30
  frame.next:SetHeight(math.max(1, shown * 20))
  local least = noList() and fixed or fixed + 12 + math.min(shown, 3) * 20
  GD.Bounds(least)
  if frame.sizing ~= true then
    frame:SetWidth(GD.Width())
    if noList() then
      frame:SetHeight(fixed)
    elseif g.h then
      frame:SetHeight(math.max(g.h, least))
    else
      frame:SetHeight(fixed + 12 + shown * 20)
    end
  end
  GD.ModeBar()                          -- (its button's label goes by the width)
  GD.DungeonButtons()
  frame.scroll:SetShown(not noList())
  -- the list's area: what the window has left under the step box (at least one row)
  local room = (frame:GetHeight() or 0) - ((GD.top or 34) + (cur:GetHeight() or 60) + 20) - 30
  frame.scroll:SetHeight(math.max(20, math.floor(room / 20) * 20))
  local w = frame.scroll:GetWidth()
  if w and w > 0 then frame.next:SetWidth(w) end
  -- the list starts at the next step (the first row after the step you're on), however the window
  -- was sized or moved - unless you scrolled it yourself since the route last moved on
  GD:ScrollNext()
end
function GD:ScrollNext()
  if not frame then return end
  local sc = frame.scroll
  if sc.byHand then sc:ScrollTo(sc:GetVerticalScroll() or 0); return end
  local at = 0
  for i, r in ipairs(rows) do
    if r.wanted and r.index and r.index > (GD.focus or 1) then at = (i - 1) * 20; break end
  end
  sc:ScrollTo(at)
end

function GD:ResetSize()
  local g = Q.db.guide
  g.w, g.h = nil, nil
  if frame then frame.scroll:ScrollTo(0) end
  GD:Refresh()
end

-- the guide's setting is on but the window isn't there: another addon's code hid it, or it was hidden while the whole
-- interface was (Alt+Z, a cinematic, a dialogue addon - the window gets no OnHide then), bug job T-0034. It comes back,
-- and who hid it is noted in QuesticusDB.uiDebug.guideHide (the last 5). At most 3 times in 5 minutes
local back = {}
function GD.Guard()
  if not frame or frame:IsShown() or not Q.db.guide.shown or not Q.char.surveyDone or Q.Tuck.On() then return end
  if not UIParent:IsShown() or (Q.CollectOnly and Q.CollectOnly()) then return end
  local t = GetTime and GetTime() or 0
  for i = #back, 1, -1 do if t - back[i] > 300 then table.remove(back, i) end end
  if #back >= 3 then return end
  back[#back + 1] = t
  Q.db.uiDebug = type(Q.db.uiDebug) == "table" and Q.db.uiDebug or {}
  local log = type(Q.db.uiDebug.guideHide) == "table" and Q.db.uiDebug.guideHide or {}
  Q.db.uiDebug.guideHide = log
  log[#log + 1] = (date and date("%m-%d %H:%M:%S ") or "") .. (GD.hiddenBy or "hidden with the whole interface")
  GD.hiddenBy = nil
  if #log > 5 then table.remove(log, 1) end
  Q:ShowGuide()
end
if UIParent and UIParent.HookScript then
  UIParent:HookScript("OnShow", function() if not Q.off then Q.After(0.5, function() GD.Guard() end) end end)
end
-- shown, but with no place on the screen (its anchor was taken away): back to its spot
local function checkPlace()
  if not frame or not frame:IsShown() or frame.sizing or not frame.GetRect then return end
  if Q.Layout and Q.Layout.Active and Q.Layout:Active() then return end
  if frame:GetRect() ~= nil then return end
  local g = Q.db.guide
  T.PlaceAt(frame, g.at)
end

function Q:ShowGuide()
  if Q.CollectOnly and Q.CollectOnly() then
    Q:Print(L["collection mode is on - Questicus only records (/qc collectonly to guide again)"])
    return
  end
  if not frame then build() end
  local g = Q.db.guide
  -- (it comes out of what stood for it)
  local spot = not frame:IsShown() and Q.Tuck.On() and Q.Tuck.Spot() or nil
  local from = spot and spot:IsVisible() and Q.Slide.Rect(spot) or nil
  if g.at and not frame:IsShown() then
    T.PlaceAt(frame, g.at)
    frame.ccOwnSpot = true
    frame.__fromDock = nil
  end
  frame:Show()
  Q.Tuck.Gone()
  checkPlace()
  GD:Refresh()
  if from then Q.Slide.Untucked(from) end
end
-- closed, also when it was only tucked away
function Q:HideGuide()
  Q.db.guide.shown = false
  if Q.char then Q.char.runLent = nil end
  if frame and frame:IsShown() then frame:Hide() end
  Q.db.guide.shown = false
  Q.Tuck.Gone()
end
function Q:ToggleGuide()
  if frame and frame:IsShown() then
    Q:HideGuide()
  else
    Q.db.guide.shown = true
    Q:ShowGuide()
  end
end
GD.Frame = function() return frame end
GD.Make = function() if not frame then build() end return frame end
GD.Card = function() return cur end

Q:On("QC_PLAN_UPDATED", function()
  GD.focus = 1
  if Q.db.guide.shown and Q.char.surveyDone then
    if Q.db.guide.tucked and not Q.Tuck.On() then Q.Tuck.Tuck()        -- (tucked away before the setup questions)
    elseif Q.Tuck.On() then GD.Make()
    elseif not frame then build(); frame:Show() else GD.Guard() end
    checkPlace()
  end
  GD:Refresh()
end)
Q:On("QC_QUESTS_CHANGED", function() GD:Refresh() end)
Q:On("PLAYER_XP_UPDATE", function() GD:Refresh() end)
Q:On("QC_READY", function()
  if Q.db.guide.shown and Q.char.surveyDone then if Q.db.guide.tucked then Q.Tuck.Tuck() else Q:ShowGuide() end end
end)
Q:Command("guide", "show / hide the guide", function() Q:ToggleGuide() end)
Q:Command("guidesize", "put the guide window back to its automatic size", function() GD:ResetSize() end)

-- a new look (Options > Look): paint the step again in the new colours
-- (and once more a moment later: a new font (Ellesmere mode) changes how tall the text is, so the
-- step box and the list under it are measured again once the text has its new size)
Q:On("QC_LOOK", function()
  if not (GD.Frame and GD.Frame()) then return end
  GD:Refresh()
  Q.After(0.1, function() if GD.Frame() then GD:Refresh() end end)
end)
